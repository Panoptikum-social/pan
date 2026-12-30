defmodule PanWeb.Api.SearchController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.{Header, Response, Schema}
  alias PanWeb.Api.{Helpers, Schemas}

  tags ["search"]

  operation :search,
    operation_id: "search",
    summary: "Search by type",
    description:
      "Redirects to the search for categories, podcasts, episodes or personas. " <>
        "With curl, `-L` follows the redirect.",
    parameters: [
      filter: [
        in: :query,
        required: true,
        description: "The search term; send exactly one of these",
        style: :deepObject,
        explode: true,
        schema: %Schema{
          type: :object,
          properties:
            Map.new([:category, :podcast, :episode, :persona], &{&1, %Schema{type: :string}})
        },
        example: %{podcast: "science"}
      ]
    ],
    responses: [
      found: %Response{
        description: "The address of the search for this type",
        headers: %{
          "Location" => %Header{description: "Where to go on", schema: %Schema{type: :string}}
        }
      },
      precondition_failed: Schemas.response("The parameter is missing", Schemas.ErrorDocument)
    ]

  def search(conn, params) do
    case params["filter"] do
      %{"category" => category} ->
        redirect(conn, to: api_category_path(conn, :search, filter: category))

      %{"podcast" => podcast} ->
        redirect(conn, to: api_podcast_path(conn, :search, filter: podcast))

      %{"episode" => episode} ->
        redirect(conn, to: api_episode_path(conn, :search, filter: episode))

      %{"persona" => persona} ->
        redirect(conn, to: api_persona_path(conn, :search, filter: persona))

      _ ->
        Helpers.send_error(
          conn,
          412,
          "Precondition Failed",
          "Expecting parameter filter[category|podcast|episode|persona]=searchterm"
        )
    end
  end
end
