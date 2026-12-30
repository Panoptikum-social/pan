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
             "delete /jsonapi/pan/opmls/{id}",
             "get /jsonapi/alternate_feeds/{id}",
             "get /jsonapi/categories",
             "get /jsonapi/categories/search",
             "get /jsonapi/categories/{id}",
             "get /jsonapi/chapters/{id}",
             "get /jsonapi/enclosures/{id}",
             "get /jsonapi/engagements/{id}",
             "get /jsonapi/episodes",
             "get /jsonapi/episodes/search",
             "get /jsonapi/episodes/{id}",
             "get /jsonapi/feeds/{id}",
             "get /jsonapi/follows/{id}",
             "get /jsonapi/gigs/{id}",
             "get /jsonapi/languages",
             "get /jsonapi/languages/{id}",
             "get /jsonapi/likes/{id}",
             "get /jsonapi/pan/categories/my",
             "get /jsonapi/pan/delegations/{id}",
             "get /jsonapi/pan/feed_backlogs/{id}",
             "get /jsonapi/pan/opmls",
             "get /jsonapi/pan/opmls/{id}",
             "get /jsonapi/pan/podcasts/also_liked",
             "get /jsonapi/pan/podcasts/also_listened_to",
             "get /jsonapi/pan/podcasts/i_follow",
             "get /jsonapi/pan/podcasts/i_like",
             "get /jsonapi/pan/podcasts/i_subscribed",
             "get /jsonapi/pan/podcasts/{id}/trigger_episode_update",
             "get /jsonapi/pan/podcasts/{id}/trigger_update",
             "get /jsonapi/pan/recommendations/my",
             "get /jsonapi/pan/users/my",
             "get /jsonapi/personas",
             "get /jsonapi/personas/search",
             "get /jsonapi/personas/{id}",
             "get /jsonapi/podcasts",
             "get /jsonapi/podcasts/last_updated",
             "get /jsonapi/podcasts/most_liked",
             "get /jsonapi/podcasts/most_subscribed",
             "get /jsonapi/podcasts/search",
             "get /jsonapi/podcasts/{id}",
             "get /jsonapi/recommendations",
             "get /jsonapi/recommendations/random",
             "get /jsonapi/recommendations/{id}",
             "get /jsonapi/search",
             "get /jsonapi/subscriptions/{id}",
             "get /jsonapi/users",
             "get /jsonapi/users/{id}",
             "patch /jsonapi/pan/personas/{id}",
             "patch /jsonapi/pan/update_password",
             "patch /jsonapi/pan/update_user",
             "post /jsonapi/login",
             "post /jsonapi/pan/delegations/toggle",
             "post /jsonapi/pan/feed_backlogs",
             "post /jsonapi/pan/follow_all_subscribed_podcasts",
             "post /jsonapi/pan/follows/toggle",
             "post /jsonapi/pan/gigs/toggle",
             "post /jsonapi/pan/like_all_subscribed_podcasts",
             "post /jsonapi/pan/likes/toggle",
             "post /jsonapi/pan/opmls",
             "post /jsonapi/pan/opmls/{id}/import",
             "post /jsonapi/pan/personas/{id}/cancel_redirect",
             "post /jsonapi/pan/personas/{id}/claim",
             "post /jsonapi/pan/personas/{id}/redirect",
             "post /jsonapi/pan/recommendations",
             "post /jsonapi/pan/subscriptions/toggle",
             "post /jsonapi/users"
           ]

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
end
