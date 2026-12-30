defmodule PanWeb.ApiSpecHelpers do
  @moduledoc "Helpers for tests that check API responses against the OpenAPI spec."
  import Phoenix.ConnTest
  import Plug.Conn, only: [put_req_header: 3]

  @endpoint PanWeb.Endpoint

  @doc "Sends a GET request; the result can go into `assert_operation_response/2`."
  def get_with_spec(conn, path) do
    conn
    |> put_req_header("accept", "application/vnd.api+json")
    |> get(path)
    |> OpenApiSpex.Plug.PutApiSpec.call(PanWeb.Api.ApiSpec)
  end

  @doc """
  The types in `included`, sorted. Check that every expected one is there,
  otherwise its schema isn't checked.
  """
  def included_types(response),
    do: response["included"] |> Enum.map(& &1["type"]) |> Enum.uniq() |> Enum.sort()
end
