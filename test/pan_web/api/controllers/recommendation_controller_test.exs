defmodule PanWeb.Api.RecommendationControllerTest do
  @moduledoc """
  Responses of the endpoints for recommendations, categories, languages, users,
  the search and the login against the OpenAPI spec. `searchCategories` needs
  Manticore, its response has the schema of `listCategories`.
  """
  use PanWeb.ConnCase

  import Ecto.Query, only: [from: 2]
  import OpenApiSpex.TestAssertions
  import Pan.Parser.MyDateTime, only: [now: 0]
  import PanWeb.ApiSpecHelpers

  alias Pan.Repo

  alias PanWeb.{
    Category,
    Chapter,
    Episode,
    Follow,
    Language,
    Like,
    Manifestation,
    Persona,
    Podcast,
    Recommendation,
    Subscription,
    User
  }

  setup %{conn: conn} do
    unique = System.unique_integer([:positive])
    parent = Repo.insert!(%Category{title: "Parent #{unique}"})
    category = Repo.insert!(%Category{title: "Category #{unique}", parent_id: parent.id})
    Repo.insert!(%Category{title: "Child #{unique}", parent_id: category.id})

    podcast =
      Repo.insert!(%Podcast{title: "Podcast #{unique}", update_intervall: 24, next_update: now()})

    Repo.insert_all("categories_podcasts", [%{category_id: category.id, podcast_id: podcast.id}])
    episode = Repo.insert!(%Episode{podcast_id: podcast.id, title: "Episode"})
    chapter = Repo.insert!(%Chapter{episode_id: episode.id, start: "00:01", title: "Start"})
    user = insert_user("sharing", %{share_subscriptions: true, share_follows: true})

    Repo.insert!(%Subscription{user_id: user.id, podcast_id: podcast.id})
    Repo.insert!(%Follow{follower_id: user.id, podcast_id: podcast.id})
    Repo.insert!(%Like{enjoyer_id: user.id, category_id: category.id})
    Repo.insert!(%Like{enjoyer_id: user.id, user_id: insert_user("liked").id})

    %{
      conn: with_token(conn, user),
      user: user,
      category: category,
      podcast: podcast,
      episode: episode,
      chapter: chapter
    }
  end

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

  describe "recommendations" do
    setup %{user: user} = context do
      recommendations =
        for key <- [:podcast, :episode, :chapter], into: %{} do
          attrs = %{String.to_existing_atom("#{key}_id") => context[key].id}

          {key,
           %Recommendation{user_id: user.id, comment: "Nice"} |> struct(attrs) |> Repo.insert!()}
        end

      %{recommendations: recommendations}
    end

    test "listRecommendations", %{conn: conn} do
      response =
        conn
        |> get_with_spec("/jsonapi/recommendations")
        |> assert_response(200, "listRecommendations")

      assert included_types(response) == ~w(chapter episode podcast user)
      assert response["links"]["self"] =~ "/jsonapi/recommendations?"
      assert hd(response["data"])["attributes"]["user-name"] == "Test User"
    end

    test "getRecommendation", %{conn: conn, recommendations: recommendations} do
      for {key, recommendation} <- recommendations do
        response =
          conn
          |> get_with_spec("/jsonapi/recommendations/#{recommendation.id}")
          |> assert_response(200, "getRecommendation")

        assert included_types(response) == [to_string(key), "user"]
      end

      conn
      |> get_with_spec("/jsonapi/recommendations/999999999")
      |> assert_response(404, "getRecommendation")
    end

    test "listMyRecommendations", %{conn: conn, recommendations: %{podcast: recommendation}} do
      response =
        conn
        |> get_with_spec("/jsonapi/pan/recommendations/my")
        |> assert_response(200, "listMyRecommendations")

      assert Enum.map(response["data"], & &1["id"]) == [to_string(recommendation.id)]
      assert included_types(response) == ~w(podcast)
    end

    test "createRecommendation", %{conn: conn} = context do
      path = "/jsonapi/pan/recommendations"

      for key <- [:podcast, :episode, :chapter] do
        params = %{"#{key}_id" => "#{context[key].id}", "comment" => "Great #{key}"}

        response =
          conn |> post_with_spec(path, params) |> assert_response(200, "createRecommendation")

        assert response["data"]["attributes"]["comment"] == "Great #{key}"
        assert included_types(response) == [to_string(key), "user"]
      end

      for key <- ~w(podcast_id episode_id chapter_id) do
        conn
        |> post_with_spec(path, %{key => "999999999", "comment" => "?"})
        |> assert_response(404, "createRecommendation")
      end

      podcast_id = context.podcast.id

      conn
      |> put_req_header("content-type", "application/json")
      |> post_with_spec(path, Jason.encode!(%{podcast_id: podcast_id, comment: "JSON"}))
      |> assert_response(200, "createRecommendation")

      for {params, status} <- [
            {%{"podcast_id" => "#{podcast_id}", "comment" => ""}, 422},
            {%{"podcast_id" => "#{podcast_id}"}, 422},
            {%{"comment" => "What?"}, 412}
          ] do
        conn |> post_with_spec(path, params) |> assert_response(status, "createRecommendation")
      end
    end
  end

  test "getRandomRecommendation", %{conn: conn, podcast: podcast} do
    podcast = podcast |> Ecto.Changeset.change(episodes_count: 1) |> Repo.update!()

    # has no category (#811)
    Repo.insert!(%Podcast{
      title: "Stray",
      update_intervall: 24,
      next_update: now(),
      episodes_count: 9
    })

    response =
      conn
      |> get_with_spec("/jsonapi/recommendations/random")
      |> assert_response(200, "getRandomRecommendation")

    assert response["data"]["id"] == "random"
    assert response["data"]["relationships"]["podcast"]["data"]["id"] == to_string(podcast.id)
    assert included_types(response) == ~w(category episode podcast)

    podcast |> Ecto.Changeset.change(blocked: true) |> Repo.update!()

    conn
    |> get_with_spec("/jsonapi/recommendations/random")
    |> assert_response(404, "getRandomRecommendation")
  end

  test "getCategory and listMyCategories", %{conn: conn, category: category} do
    response =
      conn
      |> get_with_spec("/jsonapi/categories/#{category.id}")
      |> assert_response(200, "getCategory")

    assert included_types(response) == ~w(podcast)

    response =
      conn
      |> get_with_spec("/jsonapi/pan/categories/my")
      |> assert_response(200, "listMyCategories")

    assert Enum.map(response["data"], & &1["id"]) == [to_string(category.id)]
    assert included_types(response) == ~w(category)
  end

  test "listLanguages and getLanguage", %{conn: conn} do
    unique = System.unique_integer([:positive])
    language = Repo.insert!(%Language{name: "Language #{unique}", shortcode: "x#{unique}"})

    response =
      conn |> get_with_spec("/jsonapi/languages") |> assert_response(200, "listLanguages")

    assert to_string(language.id) in Enum.map(response["data"], & &1["id"])

    conn
    |> get_with_spec("/jsonapi/languages/#{language.id}")
    |> assert_response(200, "getLanguage")
  end

  test "listUsers and getUser", %{conn: conn, user: user} do
    conn |> get_with_spec("/jsonapi/users") |> assert_response(200, "listUsers")
    path = "/jsonapi/users/#{user.id}"

    response = conn |> get_with_spec(path) |> assert_response(200, "getUser")
    assert included_types(response) == ~w(category podcast user)

    Repo.update_all(from(u in User, where: u.id == ^user.id),
      set: [share_subscriptions: false, share_follows: false]
    )

    response = conn |> get_with_spec(path) |> assert_response(200, "getUser")
    assert included_types(response) == ~w(category user)
  end

  test "getMyUser", %{conn: conn, user: user} do
    persona = Repo.insert!(%Persona{pid: user.username, name: "Me"})
    Repo.insert!(%Manifestation{user_id: user.id, persona_id: persona.id})

    response = conn |> get_with_spec("/jsonapi/pan/users/my") |> assert_response(200, "getMyUser")
    assert included_types(response) == ~w(persona)
  end

  test "updateMyUser and updatePassword", %{conn: conn, user: user} do
    response =
      conn
      |> patch_with_spec("/jsonapi/pan/update_user", %{"name" => "New name"})
      |> assert_response(200, "updateMyUser")

    assert response["data"]["attributes"]["name"] == "New name"

    assert Repo.reload!(user).name == "New name"

    conn
    |> patch_with_spec("/jsonapi/pan/update_user", %{"name" => "x"})
    |> assert_response(422, "updateMyUser")

    for {confirmation, status} <- [{"a-long-secret", 200}, {"something else", 422}] do
      conn
      |> patch_with_spec("/jsonapi/pan/update_password", %{
        "password" => "a-long-secret",
        "password_confirmation" => confirmation
      })
      |> assert_response(status, "updatePassword")
    end
  end

  test "search redirects to the search for the type", %{conn: conn} do
    conn = get_with_spec(conn, "/jsonapi/search?filter[podcast]=science")
    assert redirected_to(conn) == "/jsonapi/podcasts/search?filter=science"

    build_conn() |> get_with_spec("/jsonapi/search") |> assert_response(412, "search")
  end

  test "errors without a token and for unknown IDs", %{conn: conn} do
    for {path, operation_id} <- [
          {"recommendations/my", "listMyRecommendations"},
          {"categories/my", "listMyCategories"},
          {"users/my", "getMyUser"}
        ] do
      build_conn() |> get_with_spec("/jsonapi/pan/#{path}") |> assert_response(401, operation_id)
    end

    for {path, operation_id} <- [
          {"categories", "getCategory"},
          {"languages", "getLanguage"},
          {"users", "getUser"}
        ] do
      conn
      |> get_with_spec("/jsonapi/#{path}/999999999")
      |> assert_response(404, operation_id)
    end
  end
end
