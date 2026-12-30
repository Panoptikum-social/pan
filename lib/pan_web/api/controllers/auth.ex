defmodule PanWeb.Api.Auth do
  import Plug.Conn
  import PanWeb.Api.Helpers, only: [send_401: 2]
  alias Pan.Repo
  alias PanWeb.{Manifestation, User}

  def init(opts) do
    Keyword.fetch!(opts, :repo)
  end

  def call(conn, _repo) do
    token =
      get_req_header(conn, "authorization")
      |> List.first()

    token = token && String.slice(token, 7..-1//1)

    case Phoenix.Token.verify(PanWeb.Endpoint, "user", token, max_age: 60 * 60) do
      {:ok, user_id} ->
        user = Repo.get!(User, user_id)

        if user.email_verified do
          conn
          |> assign(:current_user, user)
          |> assign(:own_persona_ids, Manifestation.persona_ids(user.id))
        else
          assign(conn, :current_user, nil)
          |> assign(
            :api_error,
            "email address not verified yet, click the verification link in the email"
          )
        end

      {:error, error} ->
        assign(conn, :current_user, nil)
        |> assign(:api_error, "token " <> Atom.to_string(error))
    end
  end

  def authenticate_api_user(conn, _opts) do
    if conn.assigns.current_user do
      conn
    else
      send_401(conn, conn.assigns.api_error)
    end
  end

  def authenticate_api_moderator(conn, _opts) do
    current_user = conn.assigns.current_user

    if current_user && current_user.moderator do
      conn
    else
      send_401(conn, conn.assigns.api_error || "Moderator account needed")
    end
  end
end
