defmodule PanWeb.Live.Docs.ApiTest do
  use PanWeb.ConnCase

  import Phoenix.LiveViewTest

  alias PanWeb.Api.{ApiSpec, Docs}

  test "shows every endpoint and object of the spec", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/docs/api")
    spec = ApiSpec.spec()

    for {_tag, endpoints} <- Docs.endpoints(spec), endpoint <- endpoints do
      assert has_element?(view, "section##{endpoint.id}", endpoint.path)
      assert has_element?(view, "nav a[href='##{endpoint.id}']")
    end

    for object <- Docs.objects(spec) do
      assert has_element?(view, "section#object-#{object.name}")
    end
  end

  test "all links within the page have a target", %{conn: conn} do
    html = conn |> get("/docs/api") |> html_response(200)
    document = LazyHTML.from_document(html)
    ids = document |> LazyHTML.query("[id]") |> LazyHTML.attribute("id")

    targets =
      for "#" <> target when target != "" <-
            document |> LazyHTML.query("[lang=en] a") |> LazyHTML.attribute("href"),
          do: target

    assert targets != []
    assert Enum.uniq(targets) -- ids == []
  end

  test "shows parameters, responses and errors of an endpoint", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/docs/api")

    search = view |> element("section#searchPodcasts") |> render()
    assert search =~ "filter"
    assert search =~ "page[size]"
    assert search =~ "integer, 1–1000, default 10"
    assert search =~ "latest-episode-publishing-date"
    assert search =~ "404"
    assert search =~ "/jsonapi/podcasts/search?filter=science"

    # neither paginated nor with included objects
    most_liked = view |> element("section#listMostLikedPodcasts") |> render()
    refute most_liked =~ "included"
    refute most_liked =~ "links"

    sign_up = view |> element("section#createUser") |> render()
    assert sign_up =~ "string, 10–100 characters"
    assert sign_up =~ "422"
  end

  test "stays English for German visitors", %{conn: conn} do
    html =
      conn
      |> put_req_header("accept-language", "de")
      |> get("/docs/api")
      |> html_response(200)

    assert html =~ ~s(<html lang="de")
    assert html =~ "Login and token"
  end

  test "marks endpoints that need a token and sends it in the example" do
    operation = %OpenApiSpex.Operation{
      operationId: "deleteThing",
      tags: ["things"],
      parameters: [
        %OpenApiSpex.Parameter{name: :id, in: :path, schema: %OpenApiSpex.Schema{type: :integer}}
      ],
      responses: %{},
      security: [%{"token" => []}]
    }

    spec = %{
      ApiSpec.spec()
      | paths: %{"/things/{id}" => %OpenApiSpex.PathItem{delete: operation}}
    }

    assert [{"things", [endpoint]}] = Docs.endpoints(spec)
    assert endpoint.token?
    assert endpoint.curl =~ "-X DELETE"
    assert endpoint.curl =~ "Authorization: Bearer $TOKEN"
    assert endpoint.curl =~ "/things/1"
  end
end
