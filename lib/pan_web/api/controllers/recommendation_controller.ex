defmodule PanWeb.Api.RecommendationController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema

  alias PanWeb.{
    Api.Helpers,
    Api.Schemas,
    CategoryPodcast,
    Chapter,
    Episode,
    Podcast,
    Recommendation
  }

  alias Pan.Parser.Helpers, as: H

  tags ["recommendations"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :index,
    operation_id: "listRecommendations",
    summary: "All recommendations, newest first",
    description: "Includes the recommended podcasts, episodes and chapters, and the users.",
    parameters: [page: Schemas.page_parameter()],
    responses: [
      ok: Schemas.response("Recommendations", Schemas.RecommendationListDocument)
    ]

  def index(conn, params, _user) do
    page =
      if is_map(params["page"]) do
        get_in(params, ["page", "number"]) || "1"
      else
        "1"
      end
      |> String.to_integer()

    size =
      if is_map(params["page"]) do
        get_in(params, ["page", "size"]) || "10"
      else
        "10"
      end
      |> String.to_integer()
      |> min(1000)

    offset = (page - 1) * size

    total = Repo.aggregate(Recommendation, :count, :id)
    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_recommendation_url(:index)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    recommendations =
      from(e in Recommendation,
        order_by: [desc: :inserted_at],
        preload: [:podcast, :episode, :chapter, :user],
        limit: ^size,
        offset: ^offset
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: recommendations,
      opts: [page: links, include: "podcast,episode,chapter,user"]
    )
  end

  operation :show,
    operation_id: "getRecommendation",
    summary: "A recommendation",
    description: "Includes the recommended podcast, episode or chapter, and the user.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The recommendation", Schemas.RecommendationDocument),
      not_found: Schemas.not_found("No such recommendation")
    ]

  def show(conn, %{"id" => id}, _user) do
    recommendation =
      Repo.get(Recommendation, id)
      |> Repo.preload([:podcast, :episode, :chapter, :user])

    if recommendation do
      render(conn, "show.json-api",
        data: recommendation,
        opts: [include: "podcast,episode,chapter,user"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :random,
    operation_id: "getRandomRecommendation",
    summary: "A random recommendation",
    description:
      "Picks an episode by chance. Includes it, its podcast and a category of the podcast. " <>
        "The recommendation itself isn't stored, its ID is `random`.",
    responses: [
      ok: Schemas.response("The recommendation", Schemas.RecommendationDocument),
      not_found: Schemas.not_found("There is no podcast to recommend")
    ]

  def random(conn, _params, _user) do
    podcast =
      from(p in Podcast,
        as: :podcast,
        where: not p.blocked or is_nil(p.blocked),
        where:
          exists(from(c in CategoryPodcast, where: c.podcast_id == parent_as(:podcast).id)) and
            exists(from(e in Episode, where: e.podcast_id == parent_as(:podcast).id)),
        order_by: fragment("RANDOM()"),
        limit: 1,
        preload: :categories
      )
      |> Repo.one()

    if podcast do
      episode =
        from(e in Episode,
          where: e.podcast_id == ^podcast.id,
          order_by: fragment("RANDOM()"),
          limit: 1,
          preload: :enclosures
        )
        |> Repo.one()

      recommendation =
        %Recommendation{podcast_id: podcast.id, episode_id: episode.id, id: "random"}
        |> struct(
          podcast: podcast,
          episode: episode,
          chapter: nil,
          user: %PanWeb.User{id: 1, name: "Fortuna"}
        )
        # not a field of the schema, only the view knows it
        |> Map.put(:category, hd(podcast.categories))

      render(conn, "show.json-api",
        data: recommendation,
        opts: [include: "podcast,episode,category"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :my,
    operation_id: "listMyRecommendations",
    summary: "Your recommendations of podcasts",
    description:
      "The newest first, without those of episodes and chapters. Includes the podcasts.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Recommendations", Schemas.RecommendationListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def my(conn, _params, user) do
    recommendations =
      Repo.all(
        from(r in Recommendation,
          where:
            r.user_id == ^user.id and
              not is_nil(r.podcast_id) and
              is_nil(r.episode_id) and
              is_nil(r.chapter_id),
          order_by: [desc: :inserted_at],
          preload: [:podcast, :user, :chapter, :episode]
        )
      )

    render(conn, "index.json-api",
      data: recommendations,
      opts: [include: "podcast"]
    )
  end

  operation :create,
    operation_id: "createRecommendation",
    summary: "Recommend a podcast, an episode or a chapter",
    description:
      "Send the ID of one of the three. Includes the recommended podcast, episode or chapter, " <>
        "and you as the user.",
    security: Schemas.token(),
    request_body:
      {"The recommendation",
       %{"application/json" => [], "application/x-www-form-urlencoded" => []},
       %Schema{
         type: :object,
         properties: %{
           podcast_id: %Schema{type: :integer, example: 1},
           episode_id: %Schema{type: :integer},
           chapter_id: %Schema{type: :integer},
           comment: %Schema{
             type: :string,
             example: "Worth listening to",
             description: "Cut off after 255 bytes"
           }
         },
         required: [:comment]
       }, required: true},
    responses: [
      ok: Schemas.response("The new recommendation", Schemas.RecommendationDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("No such podcast, episode or chapter"),
      precondition_failed: Schemas.response("None of the three IDs", Schemas.ErrorDocument),
      unprocessable_entity: Schemas.response("The comment is missing", Schemas.ErrorDocument)
    ]

  def create(conn, %{"podcast_id" => id} = params, user),
    do: create(conn, Podcast, :podcast_id, id, params, user)

  def create(conn, %{"episode_id" => id} = params, user),
    do: create(conn, Episode, :episode_id, id, params, user)

  def create(conn, %{"chapter_id" => id} = params, user),
    do: create(conn, Chapter, :chapter_id, id, params, user)

  def create(conn, _params, _user) do
    Helpers.send_error(
      conn,
      412,
      "Precondition Failed",
      "Expecting parameter podcast_id, episode_id or chapter_id"
    )
  end

  defp create(conn, model, key, id, params, user) do
    with %{id: id} <- Repo.get(model, id),
         {:ok, recommendation} <-
           %Recommendation{user_id: user.id}
           |> Map.put(key, id)
           |> Recommendation.changeset(%{comment: comment(params)})
           |> Repo.insert() do
      render(conn, "show.json-api",
        data: Repo.preload(recommendation, [:podcast, :episode, :chapter, :user]),
        opts: [include: "podcast,episode,chapter,user"]
      )
    else
      nil -> Helpers.send_404(conn)
      {:error, changeset} -> conn |> put_status(422) |> render(:errors, data: changeset)
    end
  end

  defp comment(%{"comment" => comment}) when is_binary(comment), do: H.to_255(comment)
  defp comment(_params), do: nil
end
