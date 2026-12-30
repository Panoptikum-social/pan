defmodule PanWeb.Api.ApiSpecTest do
  use PanWeb.ConnCase

  # The spec itself and the twins of described routes, which their descriptions mention
  @undescribed [
    "get /jsonapi/openapi.json",
    "post /jsonapi/get_token",
    "put /jsonapi/pan/personas/{id}",
    "put /jsonapi/pan/update_password",
    "put /jsonapi/pan/update_user"
  ]

  test "the spec is served as JSON and describes every API route", %{conn: conn} do
    spec =
      conn
      |> put_req_header("accept", "application/json")
      |> get("/jsonapi/openapi.json")
      |> json_response(200)

    assert spec["openapi"] =~ ~r/^3\./

    operations =
      for {path, item} <- spec["paths"], {verb, _operation} <- item, do: "#{verb} #{path}"

    assert Enum.sort(operations) == Enum.sort(api_routes() -- @undescribed)

    ids =
      for {_path, item} <- spec["paths"], {_verb, operation} <- item, do: operation["operationId"]

    assert ids == Enum.uniq(ids)
  end

  test "every reference in the spec leads to a schema", %{conn: conn} do
    body = conn |> get("/jsonapi/openapi.json") |> response(200)
    schemas = Jason.decode!(body)["components"]["schemas"]

    references = Regex.scan(~r{"#/components/schemas/([^"]+)"}, body, capture: :all_but_first)

    assert references != []
    assert Enum.all?(List.flatten(references), &Map.has_key?(schemas, &1))
  end

  defp api_routes do
    for %{path: "/jsonapi/" <> _rest = path, verb: verb} <- PanWeb.Router.__routes__(),
        do: "#{verb} #{String.replace(path, ~r/:(\w+)/, "{\\1}")}"
  end
end
