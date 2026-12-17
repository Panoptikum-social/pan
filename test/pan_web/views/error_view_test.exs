defmodule PanWeb.ErrorViewTest do
  use PanWeb.ConnCase, async: true

  # Bring render/3 and render_to_string/3 for testing custom views
  import Phoenix.View

  test "renders 404.html for an unmatched route", %{conn: conn} do
    # not_found.html renders the full site chrome (nav/head), which reaches
    # into @conn's verified-routes/router context via Routes.static_path and
    # similar - real request state that render_to_string can't fake with a
    # hand-built conn (tried; broke deeper each layer: missing :conn key,
    # then missing phoenix_format/phoenix_view, then missing router state
    # for VerifiedRoutes). A real request through the endpoint sets all of
    # that up itself via config.exs's `render_errors: [view: PanWeb.ErrorView,
    # ...]`, so let it.
    #
    # Also: a single path segment would match the persona catch-all
    # (`live("/:pid", Live.Persona.Show, ...)`), which 200s with its own
    # "not found" UI rather than a real 404 - need something with no
    # matching route pattern at all to hit RenderErrors for real.
    conn = get(conn, "/this/path/does/not/exist")

    assert conn.status == 404
    html = response(conn, 404)
    assert html =~ "404 Not Found"
    assert html =~ "doesn&#39;t exist (anymore)"
    assert html =~ ~r{<title>\s*404 Not Found · Panoptikum\s*</title>}
  end

  # #537: a non-integer id raises Ecto.NoResultsError via PanWeb.PathId.
  test "renders 404.html for a non-integer id", %{conn: conn} do
    {404, _headers, body} = assert_error_sent(404, fn -> get(conn, "/users/abc") end)

    assert body =~ "404 Not Found"
  end

  # #741: an id beyond the integer column's range used to raise
  # DBConnection.EncodeError (500) in the query.
  test "renders 404.html for an id out of integer range", %{conn: conn} do
    {404, _headers, body} = assert_error_sent(404, fn -> get(conn, "/episodes/8603810207") end)

    assert body =~ "404 Not Found"
  end

  test "renders 500.html" do
    assert render_to_string(PanWeb.ErrorView, "500.html", []) == "Server internal error"
  end
end
