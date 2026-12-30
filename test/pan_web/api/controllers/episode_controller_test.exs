defmodule PanWeb.Api.EpisodeControllerTest do
  @moduledoc """
  Responses of the endpoints for episodes, their chapters and enclosures, and
  for feeds against the OpenAPI spec. `searchEpisodes` needs Manticore, its
  response has the schema of `listEpisodes`.
  """
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions
  import Pan.Parser.MyDateTime, only: [now: 0, time_shift: 2]
  import PanWeb.ApiSpecHelpers

  alias Pan.Repo

  alias PanWeb.{
    AlternateFeed,
    Chapter,
    Enclosure,
    Episode,
    Feed,
    Gig,
    Persona,
    Podcast,
    Recommendation,
    User
  }

  setup do
    unique = System.unique_integer([:positive])

    user =
      Repo.insert!(%User{
        name: "Test User",
        username: "user_#{unique}",
        email: "user_#{unique}@example.com"
      })

    podcast =
      Repo.insert!(%Podcast{
        title: "Podcast #{unique}",
        update_intervall: 24,
        next_update: now(),
        latest_episode_publishing_date: now()
      })

    episode =
      Repo.insert!(%Episode{
        podcast_id: podcast.id,
        title: "Episode",
        link: "https://example.com/1",
        publishing_date: time_shift(now(), minutes: -1),
        duration: "01:02:03"
      })

    chapter = Repo.insert!(%Chapter{episode_id: episode.id, start: "00:01", title: "Start"})

    enclosure =
      Repo.insert!(%Enclosure{
        episode_id: episode.id,
        url: "https://example.com/1.mp3",
        length: "1000",
        type: "audio/mpeg"
      })

    persona = Repo.insert!(%Persona{pid: "persona-#{unique}", name: "Guest"})

    Repo.insert!(%Gig{
      episode_id: episode.id,
      persona_id: persona.id,
      role: "guest",
      from_in_s: 10,
      publishing_date: now()
    })

    Repo.insert!(%Recommendation{episode_id: episode.id, user_id: user.id, comment: "Nice"})
    Repo.insert!(%Recommendation{chapter_id: chapter.id, user_id: user.id, comment: "Nice"})
    feed = Repo.insert!(%Feed{podcast_id: podcast.id, self_link_url: "https://example.com/feed"})

    alternate_feed =
      Repo.insert!(%AlternateFeed{feed_id: feed.id, title: "Old", url: "https://example.com/old"})

    %{
      podcast: podcast,
      episode: episode,
      chapter: chapter,
      enclosure: enclosure,
      feed: feed,
      alternate_feed: alternate_feed
    }
  end

  test "listEpisodes", %{conn: conn, episode: episode} do
    conn = get_with_spec(conn, "/jsonapi/episodes?page[number]=1&page[size]=1")
    response = json_response(conn, 200)

    assert [%{"id" => id}] = response["data"]
    assert id == to_string(episode.id)
    assert included_types(response) == ~w(gig persona podcast)
    assert_operation_response(conn, "listEpisodes")
  end

  test "a single object with everything that belongs to it", %{conn: conn} = context do
    for {path, operation_id, record, types} <- [
          {"episodes", "getEpisode", context.episode,
           ~w(chapter enclosure gig persona podcast recommendation)},
          {"chapters", "getChapter", context.chapter, ~w(episode recommendation)},
          {"enclosures", "getEnclosure", context.enclosure, ~w(episode)},
          {"feeds", "getFeed", context.feed, ~w(alternate_feed podcast)},
          {"alternate_feeds", "getAlternateFeed", context.alternate_feed, ~w(feed)}
        ] do
      conn = get_with_spec(conn, "/jsonapi/#{path}/#{record.id}")
      response = json_response(conn, 200)

      assert response["data"]["id"] == to_string(record.id)
      assert {path, included_types(response)} == {path, types}
      assert_operation_response(conn, operation_id)
    end
  end

  test "an episode without anything", %{conn: conn, podcast: podcast} do
    episode = Repo.insert!(%Episode{podcast_id: podcast.id, title: "Bare"})
    conn = get_with_spec(conn, "/jsonapi/episodes/#{episode.id}")

    assert json_response(conn, 200)
    assert_operation_response(conn, "getEpisode")
  end

  test "404 for unknown IDs", %{conn: conn} do
    for {path, operation_id} <- [
          {"episodes", "getEpisode"},
          {"chapters", "getChapter"},
          {"enclosures", "getEnclosure"},
          {"feeds", "getFeed"},
          {"alternate_feeds", "getAlternateFeed"}
        ] do
      conn = get_with_spec(conn, "/jsonapi/#{path}/999999999")
      assert json_response(conn, 404)
      assert_operation_response(conn, operation_id)
    end
  end
end
