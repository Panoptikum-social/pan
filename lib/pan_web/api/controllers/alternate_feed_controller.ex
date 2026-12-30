defmodule PanWeb.Api.AlternateFeedController do
  use PanWeb, :controller
  alias PanWeb.{AlternateFeed, Api.Helpers, Api.Schemas}
  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  tags ["feeds"]

  operation :show,
    operation_id: "getAlternateFeed",
    summary: "An alternate feed: another or former address of a feed",
    description: "Includes the feed it belongs to.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The alternate feed", Schemas.AlternateFeedDocument),
      not_found: Schemas.not_found("No such alternate feed")
    ]

  def show(conn, %{"id" => id}) do
    alternate_feed =
      AlternateFeed
      |> Repo.get(id)
      |> Repo.preload([:feed])

    if alternate_feed do
      render(conn, "show.json-api", data: alternate_feed)
    else
      Helpers.send_404(conn)
    end
  end
end
