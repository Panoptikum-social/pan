defmodule PanWeb.Api.ChapterController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias PanWeb.{Api.Helpers, Api.Schemas, Chapter}

  tags ["chapters"]

  operation :show,
    operation_id: "getChapter",
    summary: "A chapter of an episode",
    description: "Includes the episode and the recommendations.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The chapter", Schemas.ChapterDocument),
      not_found: Schemas.not_found("No such chapter")
    ]

  def show(conn, %{"id" => id}) do
    chapter =
      Repo.get(Chapter, id)
      |> Repo.preload([:episode, [recommendations: :user]])

    if chapter do
      render(conn, "show.json-api",
        data: chapter,
        opts: [include: "episode,recommendations"]
      )
    else
      Helpers.send_404(conn)
    end
  end
end
