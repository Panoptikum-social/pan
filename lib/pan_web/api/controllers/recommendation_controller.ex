defmodule PanWeb.Api.RecommendationController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema
  alias PanWeb.{Api.Helpers, Api.Schemas, Category, Episode, Podcast, Recommendation}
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
      |> api_episode_url(:index)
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
      "Picks an episode by chance. Includes it and its podcast. " <>
        "The recommendation itself isn't stored, its ID is `random`.",
    responses: [
      ok: Schemas.response("The recommendation", Schemas.RecommendationDocument)
    ]

  def random(conn, _params, _user) do
    podcast =
      from(p in Podcast,
        order_by: fragment("RANDOM()"),
        limit: 1,
        preload: [:episodes, :languages, :categories, :feeds, engagements: :persona]
      )
      |> Repo.one()

    category =
      Repo.get(Category, List.first(podcast.categories).id)
      |> Repo.preload([:parent, :children, :podcasts])

    episode = Enum.random(podcast.episodes)

    episode =
      Repo.get(Episode, episode.id)
      |> Repo.preload([
        :podcast,
        :enclosures,
        [chapters: :recommendations],
        :contributors,
        :recommendations,
        [gigs: :persona]
      ])

    recommendation =
      %Recommendation{podcast_id: podcast.id, episode_id: episode.id, id: "random"}
      |> struct(
        podcast: podcast,
        episode: episode,
        category: category,
        chapter: nil,
        user: %PanWeb.User{id: 1, name: "Fortuna"}
      )

    render(conn, "show.json-api",
      data: recommendation,
      opts: [include: "podcast,episode,category"]
    )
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
      {"The recommendation", "application/x-www-form-urlencoded",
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
      not_found: Schemas.not_found("No such podcast")
    ]

  def create(conn, %{"podcast_id" => podcast_id, "comment" => comment} = _params, user) do
    comment = H.to_255(comment)
    podcast_id = String.to_integer(podcast_id)

    case Repo.get(Podcast, podcast_id) do
      %PanWeb.Podcast{} ->
        {:ok, recommendation} =
          %Recommendation{podcast_id: podcast_id, comment: comment, user_id: user.id}
          |> Recommendation.changeset()
          |> Repo.insert()

        recommendation = Repo.preload(recommendation, [:podcast, :episode, :chapter, :user])

        render(conn, "show.json-api",
          data: recommendation,
          opts: [include: "podcast,user"]
        )

      nil ->
        Helpers.send_404(conn)
    end
  end

  def create(conn, %{"episode_id" => episode_id, "comment" => comment}, user) do
    comment = H.to_255(comment)
    episode_id = String.to_integer(episode_id)

    {:ok, recommendation} =
      %Recommendation{episode_id: episode_id, comment: comment, user_id: user.id}
      |> Recommendation.changeset()
      |> Repo.insert()

    recommendation = Repo.preload(recommendation, [:podcast, :episode, :chapter, :user])

    render(conn, "show.json-api",
      data: recommendation,
      opts: [include: "episode,user"]
    )
  end

  def create(conn, %{"chapter_id" => chapter_id, "comment" => comment}, user) do
    comment = H.to_255(comment)
    chapter_id = String.to_integer(chapter_id)

    {:ok, recommendation} =
      %Recommendation{chapter_id: chapter_id, comment: comment, user_id: user.id}
      |> Recommendation.changeset()
      |> Repo.insert()

    recommendation = Repo.preload(recommendation, [:podcast, :episode, :chapter, :user])

    render(conn, "show.json-api",
      data: recommendation,
      opts: [include: "chapter,user"]
    )
  end
end
