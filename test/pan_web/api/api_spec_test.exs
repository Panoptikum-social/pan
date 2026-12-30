defmodule PanWeb.Api.ApiSpecTest do
  use PanWeb.ConnCase

  test "the spec is served as JSON, with the documented endpoints only", %{conn: conn} do
    spec =
      conn
      |> put_req_header("accept", "application/json")
      |> get("/jsonapi/openapi.json")
      |> json_response(200)

    assert spec["openapi"] =~ ~r/^3\./

    operations =
      for {path, item} <- spec["paths"], {verb, _operation} <- item, do: "#{verb} #{path}"

    assert Enum.sort(operations) == [
             "get /jsonapi/alternate_feeds/{id}",
             "get /jsonapi/categories",
             "get /jsonapi/chapters/{id}",
             "get /jsonapi/enclosures/{id}",
             "get /jsonapi/episodes",
             "get /jsonapi/episodes/search",
             "get /jsonapi/episodes/{id}",
             "get /jsonapi/feeds/{id}",
             "get /jsonapi/podcasts",
             "get /jsonapi/podcasts/last_updated",
             "get /jsonapi/podcasts/most_liked",
             "get /jsonapi/podcasts/most_subscribed",
             "get /jsonapi/podcasts/search",
             "get /jsonapi/podcasts/{id}",
             "post /jsonapi/users"
           ]
  end

  test "every reference in the spec leads to a schema", %{conn: conn} do
    body = conn |> get("/jsonapi/openapi.json") |> response(200)
    schemas = Jason.decode!(body)["components"]["schemas"]

    references = Regex.scan(~r{"#/components/schemas/([^"]+)"}, body, capture: :all_but_first)

    assert references != []
    assert Enum.all?(List.flatten(references), &Map.has_key?(schemas, &1))
  end
end
