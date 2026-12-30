defmodule PanWeb.Api.CategoryControllerTest do
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions

  alias OpenApiSpex.Plug.PutApiSpec
  alias Pan.Repo
  alias PanWeb.{Api.ApiSpec, Category}

  describe "index/3" do
    test "returns the top-level categories with their children, as specified (#787)", %{
      conn: conn
    } do
      unique = System.unique_integer([:positive])
      parent = Repo.insert!(%Category{title: "Parent #{unique}"})
      child = Repo.insert!(%Category{title: "Child #{unique}", parent_id: parent.id})

      conn =
        conn
        |> put_req_header("accept", "application/vnd.api+json")
        |> get("/jsonapi/categories")
        |> PutApiSpec.call(ApiSpec)

      response = json_response(conn, 200)
      child_id = to_string(child.id)

      assert %{"relationships" => %{"children" => %{"data" => [%{"id" => ^child_id}]}}} =
               Enum.find(response["data"], &(&1["id"] == to_string(parent.id)))

      refute Enum.any?(response["data"], &(&1["id"] == child_id))

      assert %{"attributes" => %{"title" => title}} =
               Enum.find(response["included"], &(&1["id"] == child_id))

      assert title == child.title
      assert_operation_response(conn, "listCategories")
    end
  end
end
