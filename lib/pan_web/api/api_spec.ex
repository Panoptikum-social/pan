defmodule PanWeb.Api.ApiSpec do
  @moduledoc """
  The OpenAPI 3 spec of the JSON API, served at `/jsonapi/openapi.json`.

  The paths come from the router: every action with an `operation/2` in its
  controller is part of the spec, all others are missing from it.
  """
  @behaviour OpenApiSpex.OpenApi

  alias OpenApiSpex.{
    Components,
    Info,
    OpenApi,
    Operation,
    PathItem,
    Paths,
    SecurityScheme,
    Server
  }

  @impl true
  def spec do
    %OpenApi{
      info: %Info{
        title: "Panoptikum API",
        version: "1.0",
        description: """
        The JSON API of Panoptikum. Responses follow the [JSON:API](https://jsonapi.org) format. \
        Requests don't: send their parameters at the top level.

        This spec is being built up and doesn't cover all endpoints yet.
        """
      },
      servers: [Server.from_endpoint(PanWeb.Endpoint)],
      paths: paths(),
      components: %Components{
        securitySchemes: %{
          "token" => %SecurityScheme{
            type: "http",
            scheme: "bearer",
            description: "The token from `POST /jsonapi/login`, valid for one hour."
          }
        }
      }
    }
    |> OpenApiSpex.resolve_schema_modules()
  end

  # Some actions have two routes, but an operation ID may occur only once:
  # OpenApiSpex numbers them ("updatePersona (2)"). The spec has one of them
  # only, PATCH instead of PUT and login instead of get_token, the
  # descriptions mention the other.
  defp paths do
    for {path, item} <- Paths.from_router(PanWeb.Router),
        path != "/jsonapi/get_token",
        into: %{} do
      item = if item.patch, do: %{item | put: nil}, else: item
      {path, item |> Map.from_struct() |> Map.new(&unnumbered/1) |> then(&struct(PathItem, &1))}
    end
  end

  defp unnumbered({method, %Operation{operationId: id} = operation}),
    do: {method, %{operation | operationId: String.replace(id, ~r/ \(\d+\)$/, "")}}

  defp unnumbered(other), do: other
end
