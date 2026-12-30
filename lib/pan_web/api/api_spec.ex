defmodule PanWeb.Api.ApiSpec do
  @moduledoc """
  The OpenAPI 3 spec of the JSON API, served at `/jsonapi/openapi.json`.

  The paths come from the router: every action with an `operation/2` in its
  controller is part of the spec, all others are missing from it.
  """
  @behaviour OpenApiSpex.OpenApi

  alias OpenApiSpex.{Components, Info, OpenApi, Paths, SecurityScheme, Server}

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

  # PUT and PATCH routes lead to the same action, but an operation ID may occur
  # only once: OpenApiSpex numbers them ("updatePersona (2)"). The spec has
  # PATCH only, the descriptions mention PUT.
  defp paths do
    Map.new(Paths.from_router(PanWeb.Router), fn
      {path, %{patch: %{operationId: id} = patch, put: %{}} = item} ->
        patch = %{patch | operationId: String.replace(id, ~r/ \(\d+\)$/, "")}
        {path, %{item | patch: patch, put: nil}}

      other ->
        other
    end)
  end
end
