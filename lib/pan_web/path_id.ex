defmodule PanWeb.PathId do
  @moduledoc """
  Integer ids from URL paths. Without this check a path like `/users/abc`
  reaches `Repo.get!/2`, raises `Ecto.Query.CastError` and answers 400 Bad
  Request instead of 404 Not Found (#537). An id beyond the range of the
  `integer` id columns would raise `DBConnection.EncodeError` (500) in the
  query (#741).
  """

  @max_id 2_147_483_647

  @doc "Parses `id` as an integer; raises `Ecto.NoResultsError` (404) if it isn't a possible id."
  def to_integer!(id, queryable) do
    case Integer.parse(id) do
      {integer, ""} when integer in 1..@max_id//1 -> integer
      _ -> raise Ecto.NoResultsError, queryable: queryable
    end
  end
end
