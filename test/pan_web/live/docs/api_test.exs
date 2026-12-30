defmodule PanWeb.Live.Docs.ApiTest do
  use PanWeb.ConnCase

  import Phoenix.LiveViewTest

  alias PanWeb.Api.{ApiSpec, Docs}

  defp sections, do: Enum.map(Docs.endpoints(ApiSpec.spec()), &elem(&1, 0))

  test "the overview lists every endpoint, the page of its area describes it", %{conn: conn} do
    {:ok, overview, _html} = live(conn, "/docs/api")

    for {tag, endpoints} <- Docs.endpoints(ApiSpec.spec()) do
      {:ok, view, _html} = live(conn, "/docs/api/#{tag}")

      for endpoint <- endpoints do
        assert has_element?(overview, "a[href='/docs/api/#{tag}##{endpoint.id}']")
        assert has_element?(view, "section##{endpoint.id}", endpoint.path)
        assert has_element?(view, "nav a[href='##{endpoint.id}']")
      end
    end
  end

  test "the objects have their own page", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/docs/api/objects")

    for object <- Docs.objects(ApiSpec.spec()) do
      assert has_element?(view, "section#object-#{object.name}")
    end
  end

  test "404 for an unknown area", %{conn: conn} do
    assert_error_sent(404, fn -> get(conn, "/docs/api/nonsense") end)
  end

  test "all links within the documentation have a target", %{conn: conn} do
    pages = ["/docs/api", "/docs/api/objects" | Enum.map(sections(), &"/docs/api/#{&1}")]

    documents =
      Map.new(pages, fn page ->
        {page, conn |> get(page) |> html_response(200) |> LazyHTML.from_document()}
      end)

    targets =
      for {page, document} <- documents,
          href <- document |> LazyHTML.query("div[lang=en] a") |> LazyHTML.attribute("href"),
          %URI{host: nil} = uri <- [URI.parse(href)],
          uniq: true,
          do: {uri.path || page, uri.fragment}

    assert length(targets) > length(pages)

    for {page, id} <- targets do
      assert document = documents[page], "no page #{page}"
      ids = document |> LazyHTML.query("[id]") |> LazyHTML.attribute("id")
      assert is_nil(id) or id in ids, "no #{id} on #{page}"
    end
  end

  test "shows parameters, responses and errors of an endpoint", %{conn: conn} do
    {:ok, view, _html} = live(conn, "/docs/api/podcasts")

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

    {:ok, view, _html} = live(conn, "/docs/api/users")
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
