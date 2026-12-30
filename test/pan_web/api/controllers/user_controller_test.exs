defmodule PanWeb.Api.UserControllerTest do
  use PanWeb.ConnCase

  alias Pan.Repo
  alias PanWeb.User

  @password "a-long-secret"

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
