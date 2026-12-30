defmodule PanWeb.Api.PodcastControllerTest do
  use PanWeb.ConnCase

  import Ecto.Query, only: [from: 2]
  import OpenApiSpex.TestAssertions
  import Pan.Parser.MyDateTime, only: [now: 0, time_shift: 2]

  alias Pan.Repo

  alias PanWeb.{
    Api.ApiSpec,
    ApiRequestError,
    Category,
    Enclosure,
    Engagement,
    Episode,
    Feed,
    FormerPodcast,
    Language,
    Persona,
    Podcast,
    Recommendation,
    User
  }

  defp insert_user(_context) do
    user =
      %User{
        name: "Test User",
        username: "test_user_#{System.unique_integer([:positive])}",
        email: "test_user_#{System.unique_integer([:positive])}@example.com",
        email_verified: true
      }
      |> Repo.insert!()

    token = Phoenix.Token.sign(PanWeb.Endpoint, "user", user.id)

    %{user: user, token: token}
  end

  defp insert_podcast(attrs) do
    %Podcast{}
    |> Podcast.changeset(
      Map.merge(
        %{
          title: "Test Podcast #{System.unique_integer([:positive])}",
          update_intervall: 24,
          next_update: now()
        },
        attrs
      )
    )
    |> Repo.insert!()
  end

  defp authenticated_conn(conn, token) do
    conn
    |> put_req_header("accept", "application/vnd.api+json")
    |> put_req_header("authorization", "Bearer #{token}")
  end

  defp first_error(conn, status), do: json_response(conn, status)["errors"] |> List.first()

  # one of everything the podcast endpoints include
  defp insert_full_podcast(user) do
    unique = System.unique_integer([:positive])

    podcast =
      insert_podcast(%{
        description: "About tests",
        latest_episode_publishing_date: time_shift(now(), hours: -1),
        publication_frequency: 7.5,
        last_error_occured: now()
      })
      |> Ecto.Changeset.change(
        subscriptions_count: 1_000_000,
        likes_count: 1_000_000,
        unique_identifier: Ecto.UUID.generate()
      )
      |> Repo.update!()

    episode =
      Repo.insert!(%Episode{
        podcast_id: podcast.id,
        title: "Episode",
        link: "https://example.com/1",
        publishing_date: now(),
        duration: "01:02:03"
      })

    Repo.insert!(%Enclosure{episode_id: episode.id, url: "https://example.com/1.mp3"})
    Repo.insert!(%Feed{podcast_id: podcast.id, self_link_url: "https://example.com/#{unique}"})
    Repo.insert!(%Recommendation{podcast_id: podcast.id, user_id: user.id, comment: "Nice"})
    persona = Repo.insert!(%Persona{pid: "persona-#{unique}", name: "Host"})

    Repo.insert!(%Engagement{
      podcast_id: podcast.id,
      persona_id: persona.id,
      role: "host",
      from: ~D[2020-01-01]
    })

    category = Repo.insert!(%Category{title: "Category #{unique}"})
    language = Repo.insert!(%Language{name: "Language #{unique}", shortcode: "x#{unique}"})
    Repo.insert_all("categories_podcasts", [%{category_id: category.id, podcast_id: podcast.id}])
    Repo.insert_all("languages_podcasts", [%{language_id: language.id, podcast_id: podcast.id}])

    podcast
  end

  defp get_with_spec(conn, path) do
    conn
    |> put_req_header("accept", "application/vnd.api+json")
    |> get(path)
    |> OpenApiSpex.Plug.PutApiSpec.call(ApiSpec)
  end

  defp included_types(response), do: response["included"] |> Enum.map(& &1["type"]) |> Enum.uniq()

  setup [:insert_user]

  # searchPodcasts needs Manticore, so only its schema is shared with the others
  describe "responses match the OpenAPI spec" do
    test "show", %{conn: conn, user: user} do
      podcast = insert_full_podcast(user)
      conn = get_with_spec(conn, "/jsonapi/podcasts/#{podcast.id}")

      # every included type has to be there, or its schema isn't checked
      assert conn |> json_response(200) |> included_types() |> Enum.sort() ==
               ~w(category enclosure engagement episode feed language persona recommendation)

      assert_operation_response(conn, "getPodcast")
    end

    test "show, for a podcast without anything", %{conn: conn} do
      conn = get_with_spec(conn, "/jsonapi/podcasts/#{insert_podcast(%{}).id}")

      assert json_response(conn, 200)
      assert_operation_response(conn, "getPodcast")
    end

    test "show, 404 for unknown and merged podcasts", %{conn: conn} do
      Repo.insert!(%FormerPodcast{id: 999_999_996, title: "Old Show", new_id: 42})

      for id <- [999_999_999, 999_999_996] do
        conn = get_with_spec(conn, "/jsonapi/podcasts/#{id}")
        assert json_response(conn, 404)
        assert_operation_response(conn, "getPodcast")
      end
    end

    test "index", %{conn: conn, user: user} do
      insert_full_podcast(user)
      conn = get_with_spec(conn, "/jsonapi/podcasts?page[number]=1&page[size]=1")

      assert conn |> json_response(200) |> included_types() |> Enum.sort() ==
               ~w(category engagement language persona)

      assert_operation_response(conn, "listPodcasts")
    end

    test "last_updated, most_subscribed and most_liked", %{conn: conn, user: user} do
      podcast = insert_full_podcast(user)

      for {path, operation_id} <- [
            {"last_updated", "listLastUpdatedPodcasts"},
            {"most_subscribed", "listMostSubscribedPodcasts"},
            {"most_liked", "listMostLikedPodcasts"}
          ] do
        conn = get_with_spec(conn, "/jsonapi/podcasts/#{path}")
        ids = Enum.map(json_response(conn, 200)["data"], & &1["id"])
        assert to_string(podcast.id) in ids
        assert_operation_response(conn, operation_id)
      end
    end
  end

  describe "trigger_update/3" do
    test "returns 429 when the podcast was manually updated less than 5 minutes ago", %{
      conn: conn,
      token: token
    } do
      podcast = insert_podcast(%{manually_updated_at: time_shift(now(), minutes: -2)})

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_update, podcast.id))
        |> first_error(429)

      assert error["title"] == "Too many requests"
      assert error["detail"] =~ ~r/available in 1[78]\d seconds\.$/
    end

    test "returns 424 with the last error when the podcast is paused", %{
      conn: conn,
      token: token
    } do
      podcast =
        insert_podcast(%{
          update_paused: true,
          last_error_message: "feed returned 500",
          last_error_occured: time_shift(now(), minutes: -10)
        })

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_update, podcast.id))
        |> first_error(424)

      assert error["title"] == "Podcast paused"
      assert error["meta"]["last_error_message"] == "feed returned 500"

      assert error["meta"]["last_error_occured"] ==
               NaiveDateTime.to_iso8601(podcast.last_error_occured)
    end

    test "returns 424 with the last error when the podcast is retired", %{
      conn: conn,
      token: token
    } do
      podcast =
        insert_podcast(%{
          retired: true,
          last_error_message: "feed returned 500",
          last_error_occured: time_shift(now(), minutes: -10)
        })

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_update, podcast.id))
        |> first_error(424)

      assert error["title"] == "Podcast retired"
      assert error["meta"]["last_error_message"] == "feed returned 500"

      assert error["meta"]["last_error_occured"] ==
               NaiveDateTime.to_iso8601(podcast.last_error_occured)
    end
  end

  describe "trigger_episode_update/3" do
    test "returns 429 when the podcast was manually updated less than 5 minutes ago", %{
      conn: conn,
      token: token
    } do
      podcast = insert_podcast(%{manually_updated_at: time_shift(now(), minutes: -2)})

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_episode_update, podcast.id))
        |> first_error(429)

      assert error["title"] == "Too many requests"
      assert error["detail"] =~ ~r/available in 1[78]\d seconds\.$/
    end

    test "returns 424 with the last error when the podcast is paused", %{
      conn: conn,
      token: token
    } do
      podcast =
        insert_podcast(%{
          update_paused: true,
          last_error_message: "feed returned 500",
          last_error_occured: time_shift(now(), minutes: -10)
        })

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_episode_update, podcast.id))
        |> first_error(424)

      assert error["title"] == "Podcast paused"
      assert error["meta"]["last_error_message"] == "feed returned 500"

      assert error["meta"]["last_error_occured"] ==
               NaiveDateTime.to_iso8601(podcast.last_error_occured)
    end

    test "returns 424 with the last error when the podcast is retired", %{
      conn: conn,
      token: token
    } do
      podcast =
        insert_podcast(%{
          retired: true,
          last_error_message: "feed returned 500",
          last_error_occured: time_shift(now(), minutes: -10)
        })

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_episode_update, podcast.id))
        |> first_error(424)

      assert error["title"] == "Podcast retired"
      assert error["meta"]["last_error_message"] == "feed returned 500"

      assert error["meta"]["last_error_occured"] ==
               NaiveDateTime.to_iso8601(podcast.last_error_occured)
    end
  end

  describe "most_subscribed/3 and most_liked/3" do
    test "leave out blocked podcasts", %{conn: conn} do
      counts = %{subscriptions_count: 1_000_000, likes_count: 1_000_000}
      visible = insert_podcast(%{}) |> Ecto.Changeset.change(counts) |> Repo.update!()

      unset =
        insert_podcast(%{})
        |> Ecto.Changeset.change(Map.put(counts, :blocked, nil))
        |> Repo.update!()

      blocked =
        insert_podcast(%{})
        |> Ecto.Changeset.change(Map.put(counts, :blocked, true))
        |> Repo.update!()

      for action <- [:most_subscribed, :most_liked] do
        ids =
          conn
          |> put_req_header("accept", "application/vnd.api+json")
          |> get(Routes.api_podcast_path(conn, action))
          |> json_response(200)
          |> Map.fetch!("data")
          |> Enum.map(& &1["id"])

        assert to_string(visible.id) in ids
        assert to_string(unset.id) in ids
        refute to_string(blocked.id) in ids
      end
    end
  end

  describe "podcasts that no longer exist" do
    test "show returns a JSON 404 and records it", %{conn: conn} do
      error =
        conn
        |> put_req_header("accept", "application/vnd.api+json")
        |> get(Routes.api_podcast_path(conn, :show, 999_999_999))
        |> first_error(404)

      assert error["detail"] == "Podcast with Panoptikum ID 999999999 no longer exists."

      assert [%{podcast_id: 999_999_999, endpoint: "show", status: 404}] =
               Repo.all(ApiRequestError)
    end

    test "trigger_episode_update returns a JSON 404 instead of the HTML page", %{
      conn: conn,
      token: token
    } do
      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_episode_update, 999_999_999))
        |> first_error(404)

      assert error["detail"] == "Podcast with Panoptikum ID 999999999 no longer exists."
      assert [%{endpoint: "trigger_episode_update"}] = Repo.all(ApiRequestError)
    end
  end

  describe "former podcasts" do
    test "a merged id names the new id in detail and meta", %{conn: conn} do
      Repo.insert!(%FormerPodcast{id: 999_999_998, title: "Old Show", new_id: 42})

      error =
        conn
        |> put_req_header("accept", "application/vnd.api+json")
        |> get(Routes.api_podcast_path(conn, :show, 999_999_998))
        |> first_error(404)

      assert error["detail"] ==
               "Podcast with Panoptikum ID 999999998 (Old Show) was merged into the podcast " <>
                 "with Panoptikum ID 42, please use that ID."

      assert error["meta"] == %{"new_id" => 42}
    end

    test "a deleted id says so", %{conn: conn, token: token} do
      Repo.insert!(%FormerPodcast{id: 999_999_997, title: "Gone Show"})

      error =
        authenticated_conn(conn, token)
        |> get(Routes.api_podcast_path(conn, :trigger_episode_update, 999_999_997))
        |> first_error(404)

      assert error["detail"] == "Podcast with Panoptikum ID 999999997 (Gone Show) was deleted."
      refute error["meta"]
    end
  end

  describe "error recording" do
    test "records the error title and detail of a failed request", %{conn: conn, token: token} do
      podcast = insert_podcast(%{manually_updated_at: time_shift(now(), minutes: -2)})

      authenticated_conn(conn, token)
      |> get(Routes.api_podcast_path(conn, :trigger_episode_update, podcast.id))
      |> first_error(429)

      assert [%{podcast_id: id, status: 429, title: "Too many requests", detail: detail}] =
               Repo.all(ApiRequestError)

      assert id == podcast.id
      assert detail =~ "seconds."
    end

    test "does not record trigger_update, which wisspod.de doesn't poll", %{
      conn: conn,
      token: token
    } do
      podcast = insert_podcast(%{manually_updated_at: time_shift(now(), minutes: -2)})

      authenticated_conn(conn, token)
      |> get(Routes.api_podcast_path(conn, :trigger_update, podcast.id))
      |> first_error(429)

      assert Repo.all(ApiRequestError) == []
    end
  end

  describe "ApiRequestError.last_day_by_podcast/1" do
    test "groups the community's and deleted podcasts' errors, skips others and old ones" do
      category = Repo.insert!(%Category{title: "Community #{System.unique_integer([:positive])}"})
      own = insert_podcast(%{})
      other = insert_podcast(%{})
      Repo.insert_all("categories_podcasts", [%{category_id: category.id, podcast_id: own.id}])
      feed = Repo.insert!(%Feed{podcast_id: own.id, self_link_url: "https://own.example.com"})

      ApiRequestError.record(own.id, "show", 504, "Feed download failed", "403: forbidden")
      ApiRequestError.record(own.id, "trigger_episode_update", 504, "Feed download failed", "503")
      ApiRequestError.record(other.id, "show", 504, "Feed download failed", "500")
      ApiRequestError.record(999_999_999, "show", 404, "Not found", "gone")

      old = ApiRequestError.record(own.id, "show", 504, "Feed download failed", "old")

      Repo.update_all(from(e in ApiRequestError, where: e.id == ^old.id),
        set: [inserted_at: time_shift(now(), hours: -25)]
      )

      assert [own_entry, deleted] =
               ApiRequestError.last_day_by_podcast(category.id) |> Enum.sort_by(& &1.podcast_id)

      assert own_entry.podcast_id == own.id
      assert own_entry.podcast_title == own.title
      assert own_entry.count == 2
      assert own_entry.latest.detail == "503"
      assert own_entry.endpoints == ["trigger_episode_update", "show"]
      assert own_entry.feed_id == feed.id

      assert deleted.podcast_id == 999_999_999
      assert deleted.podcast_title == nil
      assert deleted.feed_id == nil
    end
  end
end
