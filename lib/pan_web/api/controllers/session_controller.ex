defmodule PanWeb.Api.SessionController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.{Header, Schema}
  alias PanWeb.Api.Schemas
  alias PanWeb.{Auth, Endpoint}
  import PanWeb.Api.Helpers, only: [send_401: 2]
  import Pan.Parser.MyDateTime, only: [now: 0, time_shift: 2]

  tags ["login"]

  operation :login,
    operation_id: "login",
    summary: "Get a token",
    description: "`/jsonapi/get_token` does the same.",
    request_body:
      Schemas.body("Your account", %{
        username: %Schema{
          type: :string,
          example: "janedoe",
          description: "The username or the email address"
        },
        password: %Schema{type: :string, format: :password, example: "a-long-secret"}
      }),
    responses: [
      ok:
        Schemas.response("The token; the ID is the one of the user", Schemas.SessionDocument,
          headers: %{
            "token" => %Header{description: "The token again", schema: %Schema{type: :string}}
          }
        ),
      unauthorized:
        Schemas.response(
          "Wrong username or password, or the email address isn't verified yet",
          Schemas.ErrorDocument
        )
    ]

  def login(conn, %{"username" => username, "password" => given_pass}) do
    conn = fetch_session(conn)

    case Auth.login_by_username_and_pass(conn, username, given_pass) do
      {:ok, conn} ->
        current_user = conn.assigns.current_user
        token = Phoenix.Token.sign(Endpoint, "user", current_user.id)

        created_at = now()

        data = %{
          id: current_user.id,
          token: token,
          created_at: created_at,
          valid_for: "1 hour",
          valid_until: time_shift(created_at, hours: 1)
        }

        conn = Plug.Conn.put_resp_header(conn, "token", token)

        render(conn, "show.json-api", data: data)

      {:error, {:unverified, _user}, _conn} ->
        send_401(
          conn,
          "email address not verified yet, click the verification link in the email"
        )

      {:error, _reason, _conn} ->
        send_401(conn, "Could not be aquired. Wrong username/password combination?")
    end
  end
end
