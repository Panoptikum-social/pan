defmodule PanWeb.Live.UserNewTest do
  use PanWeb.ConnCase

  import Phoenix.LiveViewTest

  @incomplete "The form is not filled out fully."

  test "the empty sign-up form shows no error", %{conn: conn} do
    {:ok, view, html} = live(conn, "/users/new")
    refute html =~ @incomplete
    refute render(view) =~ @incomplete
  end

  test "typing doesn't show the error before a submit", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/users/new")

    html =
      view
      |> form("form", user: %{name: "New User"})
      |> render_change()

    refute html =~ @incomplete
  end

  test "a failed submit shows the error", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/users/new")

    html =
      view
      |> form("form",
        user: %{
          name: "New User",
          username: "newuser",
          email: "new-user@example.com",
          password: "secret-password",
          password_confirmation: "secret-password",
          bot_check: "41"
        }
      )
      |> render_submit()

    assert html =~ @incomplete
  end

  describe "bot filter (#754)" do
    import Swoosh.TestAssertions
    alias PanWeb.User

    @created "has been created!"

    defp sign_up_params do
      unique = System.unique_integer([:positive])

      %{
        name: "New User",
        username: "newuser_#{unique}",
        email: "new-user-#{unique}@example.com",
        password: "secret-password",
        password_confirmation: "secret-password",
        bot_check: "42"
      }
    end

    defp submit(conn, form_params) do
      {:ok, view, _html} = live(conn, "/users/new")

      {:ok, _view, html} =
        view
        |> form("#sign-up-form", form_params)
        |> render_submit()
        |> follow_redirect(conn, "/sessions/new")

      html
    end

    test "a person gets an account and the verification email", %{conn: conn} do
      params = sign_up_params()

      assert submit(conn, user: params) =~ "@#{params.username} #{@created}"
      assert Pan.Repo.get_by(User, username: params.username)
      assert_email_sent(to: params.email)
    end

    test "a filled-in honeypot gets the same answer, but no account and no email", %{
      conn: conn
    } do
      params = sign_up_params()

      assert submit(conn, user: params, website: "https://spam.example") =~
               "@#{params.username} #{@created}"

      refute Pan.Repo.get_by(User, username: params.username)
      assert_no_email_sent()
    end

    test "a submit faster than the minimum fill-in time counts as a bot", %{conn: conn} do
      Application.put_env(:pan, :signup_min_seconds, 60)
      on_exit(fn -> Application.put_env(:pan, :signup_min_seconds, 0) end)
      params = sign_up_params()

      assert submit(conn, user: params) =~ "@#{params.username} #{@created}"
      refute Pan.Repo.get_by(User, username: params.username)
      assert_no_email_sent()
    end

    test "the honeypot is hidden from people", %{conn: conn} do
      {:ok, view, _html} = live(conn, "/users/new")

      assert has_element?(
               view,
               "div.hidden[aria-hidden=true] input[name=website][tabindex='-1']"
             )
    end
  end
end
