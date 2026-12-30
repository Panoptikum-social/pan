defmodule PanWeb.Api.EpisodeController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias PanWeb.{Api.Helpers, Api.Schemas, Episode}
  import Pan.Parser.MyDateTime, only: [now: 0]

  tags ["episodes"]

  operation :index,
    operation_id: "listEpisodes",
    summary: "All published episodes, newest first",
    description: "Includes the podcasts, gigs and contributors.",
    parameters: [page: Schemas.page_parameter()],
    responses: [
      ok: Schemas.response("Episodes", Schemas.EpisodeListDocument)
    ]

  def index(conn, params) do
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

    total =
      from(e in Episode,
        join: p in assoc(e, :podcast),
        where:
          not p.blocked and
            e.publishing_date < ^now()
      )
      |> Repo.aggregate(:count)

    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_episode_url(:index)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    episodes =
      from(e in Episode,
        join: p in assoc(e, :podcast),
        where:
          not p.blocked and
            e.publishing_date < ^now(),
        order_by: [desc: :publishing_date],
        preload: [:podcast, :gigs, :contributors],
        limit: ^size,
        offset: ^offset
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: episodes,
      opts: [page: links, include: "podcast,gigs,contributors"]
    )
  end

  operation :show,
    operation_id: "getEpisode",
    summary: "An episode",
    description:
      "Includes the podcast, chapters, recommendations, enclosures, gigs and contributors.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The episode", Schemas.EpisodeDocument),
      not_found: Schemas.not_found("No such episode")
    ]

  def show(conn, %{"id" => id}) do
    episode =
      Repo.get(Episode, id)
      |> Repo.preload([
        :podcast,
        :chapters,
        [recommendations: :user],
        :enclosures,
        :gigs,
        :contributors
      ])

    if episode do
      render(conn, "show.json-api",
        data: episode,
        opts: [include: "podcast,chapters,recommendations,enclosures,gigs,contributors"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :search,
    operation_id: "searchEpisodes",
    summary: "Search episodes",
    description: "Includes the podcasts, gigs and contributors.",
    parameters: [
      filter: [
        in: :query,
        type: :string,
        required: true,
        description: "The search term",
        example: "science"
      ],
      page: Schemas.page_parameter()
    ],
    responses: [
      ok: Schemas.response("Episodes", Schemas.EpisodeListDocument),
      not_found: Schemas.response("Nothing found", Schemas.ErrorDocument)
    ]

  def search(conn, params) do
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

    hits =
      Pan.Search.query(index: "episodes", term: params["filter"], limit: size, offset: offset)

    if hits["total"] > 0 do
      total = Enum.min([hits["total"], 10_000])
      total_pages = div(total - 1, size) + 1

      links =
        conn
        |> api_episode_url(:search)
        |> Helpers.pagination_links({page, size, total_pages}, conn)

      episode_ids = Enum.map(hits["hits"], fn hit -> hit["_id"] end)

      episodes =
        from(e in Episode,
          where: e.id in ^episode_ids,
          preload: [:podcast, :gigs, :contributors]
        )
        |> Repo.all()

      render(conn, "index.json-api",
        data: episodes,
        opts: [page: links, include: "podcast,gigs,contributors"]
      )
    else
      Helpers.send_error(
        conn,
        404,
        "Nothing found",
        "No matching episodes found in the data base."
      )
    end
  end
end
