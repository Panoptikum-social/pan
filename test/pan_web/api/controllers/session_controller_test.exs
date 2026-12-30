defmodule PanWeb.Api.SessionControllerTest do
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions
  import PanWeb.ApiSpecHelpers

  alias Pan.Repo
  alias PanWeb.User

  test "login returns the token and how long it is valid (#799)", %{conn: conn} do
    username = "user_#{System.unique_integer([:positive])}"

    user =
      Repo.insert!(%User{
        name: "Test User",
        username: username,
        email: "#{username}@example.com",
        email_verified: true,
        password_hash: Bcrypt.hash_pwd_salt("a-long-secret")
      })

    params = %{"username" => username, "password" => "a-long-secret"}
    wrong = post_with_spec(conn, "/jsonapi/login", %{params | "password" => "wrong"})
    assert json_response(wrong, 401)
    assert_operation_response(wrong, "login")

    conn = post_with_spec(conn, "/jsonapi/login", params)

    assert %{"id" => id, "attributes" => attributes} = json_response(conn, 200)["data"]
    assert id == to_string(user.id)
    assert [attributes["token"]] == get_resp_header(conn, "token")

    created_at = NaiveDateTime.from_iso8601!(attributes["created-at"])
    valid_until = NaiveDateTime.from_iso8601!(attributes["valid-until"])
    assert NaiveDateTime.diff(valid_until, created_at) == 3600
    assert_operation_response(conn, "login")
  end
end
