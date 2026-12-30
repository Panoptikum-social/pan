defmodule PanWeb.Api.FeedController do
  use PanWeb, :controller
  alias PanWeb.{Api.Helpers, Api.Schemas, Feed}
  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  tags ["feeds"]

  operation :show,
    operation_id: "getFeed",
    summary: "The feed of a podcast",
    description: "Includes the podcast and the alternate feeds.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The feed", Schemas.FeedDocument),
      not_found: Schemas.not_found("No such feed")
    ]

  def show(conn, %{"id" => id}) do
    feed =
      Repo.get(Feed, id)
      |> Repo.preload([:podcast, :alternate_feeds])

    if feed do
      render(conn, "show.json-api",
        data: feed,
        opts: [include: "podcast,alternate_feeds"]
      )
    else
      Helpers.send_404(conn)
    end
  end
end
