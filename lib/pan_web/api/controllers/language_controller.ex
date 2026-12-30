defmodule PanWeb.Api.LanguageController do
  use PanWeb, :controller
  alias PanWeb.{Api.Helpers, Api.Schemas, Language}
  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  tags ["languages"]

  operation :index,
    operation_id: "listLanguages",
    summary: "All languages",
    responses: [
      ok: Schemas.response("Languages", Schemas.LanguageListDocument)
    ]

  def index(conn, _params) do
    languages = Repo.all(Language)

    render(conn, "index.json-api", data: languages)
  end

  operation :show,
    operation_id: "getLanguage",
    summary: "A language",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The language", Schemas.LanguageDocument),
      not_found: Schemas.not_found("No such language")
    ]

  def show(conn, %{"id" => id}) do
    language = Repo.get(Language, id)

    if language do
      render(conn, "show.json-api", data: language)
    else
      Helpers.send_404(conn)
    end
  end
end
