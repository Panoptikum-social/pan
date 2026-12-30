defmodule PanWeb.Api.EnclosureController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias PanWeb.{Api.Helpers, Api.Schemas, Enclosure}

  tags ["enclosures"]

  operation :show,
    operation_id: "getEnclosure",
    summary: "An enclosure: a media file of an episode",
    description: "Includes the episode.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The enclosure", Schemas.EnclosureDocument),
      not_found: Schemas.not_found("No such enclosure")
    ]

  def show(conn, %{"id" => id}) do
    enclosure =
      Repo.get(Enclosure, id)
      |> Repo.preload(:episode)

    if enclosure do
      render(conn, "show.json-api",
        data: enclosure,
        opts: [include: "episode"]
      )
    else
      Helpers.send_404(conn)
    end
  end
end
