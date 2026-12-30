defmodule PanWeb.Api.SessionControllerTest do
  use PanWeb.ConnCase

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

    conn = post(conn, "/jsonapi/login", username: username, password: "a-long-secret")

    assert %{"id" => id, "attributes" => attributes} = json_response(conn, 200)["data"]
    assert id == to_string(user.id)
    assert [attributes["token"]] == get_resp_header(conn, "token")

    created_at = NaiveDateTime.from_iso8601!(attributes["created-at"])
    valid_until = NaiveDateTime.from_iso8601!(attributes["valid-until"])
    assert NaiveDateTime.diff(valid_until, created_at) == 3600
  end
end
