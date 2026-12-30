defmodule PanWeb.ApiSpecHelpers do
  @moduledoc "Helpers for tests that check API responses against the OpenAPI spec."
  import Phoenix.ConnTest
  import Plug.Conn, only: [put_req_header: 3]

  @endpoint PanWeb.Endpoint

  @doc "Sends a request; the result can go into `assert_operation_response/2`."
  def get_with_spec(conn, path), do: request_with_spec(conn, :get, path)
  def post_with_spec(conn, path, params \\ %{}), do: request_with_spec(conn, :post, path, params)
  def patch_with_spec(conn, path, params), do: request_with_spec(conn, :patch, path, params)

  def delete_with_spec(conn, path), do: request_with_spec(conn, :delete, path)

  defp request_with_spec(conn, method, path, params \\ nil) do
    conn
    |> put_req_header("accept", "application/vnd.api+json")
    |> dispatch(@endpoint, method, path, params)
    |> OpenApiSpex.Plug.PutApiSpec.call(PanWeb.Api.ApiSpec)
  end

  @doc "Sends the token of the user along."
  def with_token(conn, user) do
    token = Phoenix.Token.sign(PanWeb.Endpoint, "user", user.id)
    put_req_header(conn, "authorization", "Bearer #{token}")
  end

  @doc """
  The types in `included`, sorted. Check that every expected one is there,
  otherwise its schema isn't checked.
  """
  def included_types(response),
    do: response["included"] |> Enum.map(& &1["type"]) |> Enum.uniq() |> Enum.sort()
end
