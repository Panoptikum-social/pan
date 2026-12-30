defmodule PanWeb.Api.UserControllerTest do
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions

  alias OpenApiSpex.Plug.PutApiSpec
  alias Pan.Repo
  alias PanWeb.{Api.ApiSpec, User}

  @password "a-long-secret"

  defp registration(attrs \\ %{}) do
    unique = System.unique_integer([:positive])

    Map.merge(
      %{
        "name" => "Api User",
        "username" => "api_user_#{unique}",
        "email" => "api_user_#{unique}@example.com",
        "password" => @password,
        "password_confirmation" => @password,
        "bot_check" => "42"
      },
      attrs
    )
  end

  defp sign_up(conn, params) do
    conn
    |> put_req_header("accept", "application/vnd.api+json")
    |> put_req_header("content-type", "application/json")
    |> post("/jsonapi/users", Jason.encode!(params))
    |> PutApiSpec.call(ApiSpec)
  end

  describe "create/3" do
    test "signs up a user, as specified", %{conn: conn} do
      params = registration()
      assert_schema(params, "UserRegistration", ApiSpec.spec())

      conn = sign_up(conn, params)

      assert %{"data" => %{"attributes" => attributes}} = json_response(conn, 200)
      assert attributes["username"] == params["username"]
      assert attributes["email-verified"] == false
      assert Repo.get_by(User, username: params["username"])
      assert_operation_response(conn, "createUser")
    end

    test "returns 422 without bot_check and with the number 42 (#767)", %{conn: conn} do
      for params <- [Map.delete(registration(), "bot_check"), registration(%{"bot_check" => 42})] do
        conn = sign_up(conn, params)

        assert %{"errors" => errors} = json_response(conn, 422)
        assert "/data/attributes/bot-check" in Enum.map(errors, & &1["source"]["pointer"])
        refute Repo.get_by(User, username: params["username"])
        assert_operation_response(conn, "createUser")
      end
    end

    test "the specified password length is the one the code checks", %{conn: conn} do
      %{properties: %{password: %{minLength: min}}} = PanWeb.Api.Schemas.UserRegistration.schema()

      for {length, status} <- [{min - 1, 422}, {min, 200}] do
        password = String.duplicate("x", length)
        params = registration(%{"password" => password, "password_confirmation" => password})
        assert conn |> sign_up(params) |> json_response(status)
      end
    end
  end

  describe "update_password/3" do
    test "changes the password and returns the user (#782)", %{conn: conn} do
      user =
        Repo.insert!(%User{
          name: "Api User",
          username: "api_user_#{System.unique_integer([:positive])}",
          email: "api_user_#{System.unique_integer([:positive])}@example.com",
          email_verified: true
        })

      response =
        conn
        |> put_req_header("accept", "application/vnd.api+json")
        |> put_req_header(
          "authorization",
          "Bearer " <> Phoenix.Token.sign(PanWeb.Endpoint, "user", user.id)
        )
        |> patch("/jsonapi/pan/update_password", %{
          "password" => @password,
          "password_confirmation" => @password
        })
        |> json_response(200)

      assert response["data"]["attributes"]["username"] == user.username
      assert Bcrypt.verify_pass(@password, Repo.get!(User, user.id).password_hash)
    end
  end
end
