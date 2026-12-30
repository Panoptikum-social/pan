defmodule PanWeb.Api.EngagementController do
  use PanWeb, :controller
  alias PanWeb.{Api.Helpers, Api.Schemas, Engagement}
  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  tags ["engagements"]

  operation :show,
    operation_id: "getEngagement",
    summary: "An engagement: a persona's part in a podcast",
    description: "Includes the podcast and the persona.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The engagement", Schemas.EngagementDocument),
      not_found: Schemas.not_found("No such engagement")
    ]

  def show(conn, %{"id" => id}) do
    engagement =
      Repo.get(Engagement, id)
      |> Repo.preload([:persona, :podcast])

    if engagement do
      render(conn, "show.json-api",
        data: engagement,
        opts: [include: "podcast,persona"]
      )
    else
      Helpers.send_404(conn)
    end
  end
end
