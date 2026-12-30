defmodule PanWeb.Api.LikeControllerTest do
  @moduledoc """
  Responses of the endpoints for likes, follows, subscriptions, OPML files, the
  feed backlog and the user's own podcasts against the OpenAPI spec.
  """
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions
  import Pan.Parser.MyDateTime, only: [now: 0]
  import PanWeb.ApiSpecHelpers

  alias Pan.Repo

  alias PanWeb.{
    Category,
    Chapter,
    Episode,
    FeedBacklog,
    Follow,
    Like,
    Opml,
    Persona,
    Podcast,
    Subscription,
    User
  }

  setup %{conn: conn} do
    unique = System.unique_integer([:positive])
    user = insert_user("user", %{share_subscriptions: true, share_follows: true})
    [podcast, other_podcast] = for n <- 1..2, do: insert_podcast("Podcast #{unique}-#{n}")
    episode = Repo.insert!(%Episode{podcast_id: podcast.id, title: "Episode"})

    %{
      conn: with_token(conn, user),
      me: user,
      podcast: podcast,
      other_podcast: other_podcast,
      episode: episode,
      chapter: Repo.insert!(%Chapter{episode_id: episode.id, start: "00:01", title: "Start"}),
      persona: Repo.insert!(%Persona{pid: "persona-#{unique}", name: "Host"}),
      category: Repo.insert!(%Category{title: "Category #{unique}"}),
      user: insert_user("other")
    }
  end

  defp insert_podcast(title),
    do: Repo.insert!(%Podcast{title: title, update_intervall: 24, next_update: now()})

  defp insert_user(name, attrs \\ %{}) do
    username = "#{name}_#{System.unique_integer([:positive])}"

    %User{
      name: "Test User",
      username: username,
      email: "#{username}@example.com",
      email_verified: true
    }
    |> struct(attrs)
    |> Repo.insert!()
  end

  defp assert_response(conn, status, operation_id) do
    response = json_response(conn, status)
    assert_operation_response(conn, operation_id)
    response
  end

  for {path, operation, targets, owner} <- [
        {"likes", "Like", ~w(podcast episode chapter persona category user)a, "enjoyer"},
        {"follows", "Follow", ~w(podcast persona category user)a, "follower"},
        {"subscriptions", "Subscription", ~w(podcast)a, "user"}
      ] do
    test "#{path}: toggle and show", %{conn: conn} = context do
      toggle = &post_with_spec(conn, "/jsonapi/pan/#{unquote(path)}/toggle", &1)

      for target <- unquote(targets) do
        params = %{"#{target}_id" => "#{context[target].id}"}
        response = params |> toggle.() |> assert_response(200, "toggle#{unquote(operation)}")

        assert %{"created" => true, "deleted" => false} = response["data"]["attributes"]
        assert to_string(target) in included_types(response)

        # the link in the response leads to the object
        assert %{path: path} = URI.parse(response["data"]["links"]["self"])
        shown = conn |> get_with_spec(path) |> assert_response(200, "get#{unquote(operation)}")
        assert [%{"id" => id, "relationships" => relationships}] = shown["data"]
        assert id == response["data"]["id"]
        assert relationships[to_string(target)]["data"]["type"] == to_string(target)
        assert relationships[unquote(owner)]["data"]["id"] == to_string(context.me.id)

        response = params |> toggle.() |> assert_response(200, "toggle#{unquote(operation)}")
        assert %{"created" => false, "deleted" => true} = response["data"]["attributes"]
        conn |> get_with_spec(path) |> assert_response(404, "get#{unquote(operation)}")

        %{"#{target}_id" => "999999999"}
        |> toggle.()
        |> assert_response(404, "toggle#{unquote(operation)}")
      end

      # IDs as JSON numbers
      conn
      |> put_req_header("content-type", "application/json")
      |> post_with_spec(
        "/jsonapi/pan/#{unquote(path)}/toggle",
        Jason.encode!(%{podcast_id: context.podcast.id})
      )
      |> assert_response(200, "toggle#{unquote(operation)}")
    end
  end

  test "toggles without an ID", %{conn: conn} do
    for {path, operation_id} <- [{"likes", "toggleLike"}, {"follows", "toggleFollow"}] do
      conn |> post_with_spec("/jsonapi/pan/#{path}/toggle") |> assert_response(412, operation_id)
    end
  end

  test "follows and subscriptions that aren't shared", %{conn: conn} = context do
    follow = Repo.insert!(%Follow{follower_id: context.user.id, podcast_id: context.podcast.id})

    subscription =
      Repo.insert!(%Subscription{user_id: context.user.id, podcast_id: context.podcast.id})

    conn |> get_with_spec("/jsonapi/follows/#{follow.id}") |> assert_response(404, "getFollow")

    conn
    |> get_with_spec("/jsonapi/subscriptions/#{subscription.id}")
    |> assert_response(404, "getSubscription")
  end

  test "like and follow all subscribed podcasts", %{conn: conn} = context do
    Repo.insert!(%Subscription{user_id: context.me.id, podcast_id: context.podcast.id})

    for {path, operation_id} <- [
          {"like_all_subscribed_podcasts", "likeAllSubscribedPodcasts"},
          {"follow_all_subscribed_podcasts", "followAllSubscribedPodcasts"}
        ] do
      response =
        conn |> post_with_spec("/jsonapi/pan/#{path}") |> assert_response(200, operation_id)

      assert [_] = response["data"]
      assert included_types(response) == ~w(podcast user)
    end
  end

  test "lists of podcasts", %{conn: conn, me: me, podcast: podcast, other_podcast: other} do
    neighbor = insert_user("neighbor")

    for {user, podcast} <- [{me, podcast}, {neighbor, podcast}, {neighbor, other}] do
      Repo.insert!(%Like{enjoyer_id: user.id, podcast_id: podcast.id})
      Repo.insert!(%Follow{follower_id: user.id, podcast_id: podcast.id})
      Repo.insert!(%Subscription{user_id: user.id, podcast_id: podcast.id})
    end

    for {path, operation_id, expected} <- [
          {"i_like", "listPodcastsILike", podcast},
          {"i_follow", "listPodcastsIFollow", podcast},
          {"i_subscribed", "listPodcastsISubscribed", podcast},
          {"also_liked", "listPodcastsAlsoLiked", other},
          {"also_listened_to", "listPodcastsAlsoListenedTo", other}
        ] do
      response =
        conn
        |> get_with_spec("/jsonapi/pan/podcasts/#{path}")
        |> assert_response(200, operation_id)

      assert {path, Enum.map(response["data"], & &1["id"])} == {path, [to_string(expected.id)]}
    end
  end

  test "podcast updates that aren't possible", %{conn: conn, podcast: podcast} do
    for {path, operation_id} <- [
          {"trigger_update", "updatePodcast"},
          {"trigger_episode_update", "updatePodcastEpisodes"}
        ] do
      assert_status = fn id, status ->
        conn
        |> get_with_spec("/jsonapi/pan/podcasts/#{id}/#{path}")
        |> assert_response(status, operation_id)
      end

      assert_status.(999_999_999, 404)

      for {changes, status} <- [
            {%{manually_updated_at: now()}, 429},
            {%{update_paused: true}, 424},
            {%{update_paused: false, retired: true}, 424},
            {%{retired: false}, 429}
          ] do
        podcast |> Repo.reload!() |> Ecto.Changeset.change(changes) |> Repo.update!()
        assert_status.(podcast.id, status)
      end
    end
  end

  describe "OPML files" do
    test "upload, list, show and delete", %{conn: conn, me: me} do
      # the file goes to the real upload directory
      directory = "/var/phoenix/pan-uploads/opml/#{me.id}"
      on_exit(fn -> File.rmdir(directory) end)

      upload = %Plug.Upload{
        path: "materials/minimal_opml.xml",
        filename: "test-#{System.unique_integer([:positive])}.opml",
        content_type: "text/xml"
      }

      response =
        conn
        |> post_with_spec("/jsonapi/pan/opmls", %{"upload" => upload})
        |> assert_response(200, "uploadOpml")

      assert response["data"]["attributes"]["filename"] == upload.filename
      path = "/jsonapi/pan/opmls/#{response["data"]["id"]}"

      conn |> get_with_spec("/jsonapi/pan/opmls") |> assert_response(200, "listOpmls")
      response = conn |> get_with_spec(path) |> assert_response(200, "getOpml")
      assert included_types(response) == ~w(user)

      response = conn |> delete_with_spec(path) |> assert_response(200, "deleteOpml")
      assert response["data"]["attributes"]["deleted"] == true
      refute File.exists?(Path.join(directory, upload.filename))

      conn |> get_with_spec(path) |> assert_response(404, "getOpml")
      conn |> delete_with_spec(path) |> assert_response(404, "deleteOpml")
    end

    test "upload without a file", %{conn: conn} do
      for params <- [%{}, %{"upload" => "no file"}] do
        conn
        |> post_with_spec("/jsonapi/pan/opmls", params)
        |> assert_response(412, "uploadOpml")
      end
    end

    test "import", %{conn: conn, me: me} do
      for {file, status} <- [{"materials/minimal_opml.xml", 200}, {"materials/missing.xml", 422}] do
        opml =
          Repo.insert!(%Opml{user_id: me.id, path: file, filename: "x", content_type: "text/xml"})

        conn
        |> post_with_spec("/jsonapi/pan/opmls/#{opml.id}/import")
        |> assert_response(status, "importOpml")
      end

      assert Repo.get_by(FeedBacklog, user_id: me.id)

      conn
      |> post_with_spec("/jsonapi/pan/opmls/999999999/import")
      |> assert_response(404, "importOpml")
    end
  end

  test "suggest a feed", %{conn: conn} do
    path = "/jsonapi/pan/feed_backlogs"

    response =
      conn
      |> post_with_spec(path, %{"url" => "https://example.com/feed.xml"})
      |> assert_response(200, "suggestFeed")

    response =
      conn
      |> get_with_spec("#{path}/#{response["data"]["id"]}")
      |> assert_response(200, "getBacklogFeed")

    assert included_types(response) == ~w(user)

    for url <- ["", "file:///etc/passwd", "https://example.com/" <> String.duplicate("x", 255)] do
      conn |> post_with_spec(path, %{"url" => url}) |> assert_response(422, "suggestFeed")
    end

    conn |> get_with_spec("#{path}/999999999") |> assert_response(404, "getBacklogFeed")
  end
end
