defmodule PanWeb.Live.Docs.Api do
  @moduledoc """
  The documentation of the JSON API. The endpoints and objects come from the
  OpenAPI spec (`PanWeb.Api.ApiSpec`), the explanations are written here.

  `/docs/api` has the explanations and a list of all endpoints, the details are
  on one page per area (`/docs/api/podcasts`), the objects on `/docs/api/objects`.

  The API is English only, so this page is too: no gettext.
  """
  use PanWeb, :live_view

  alias PanWeb.Api.{ApiSpec, Docs}
  alias PanWeb.Component.Panel

  @purposes %{
    "categories" => "category",
    "chapters" => "episode",
    "delegations" => "persona",
    "enclosures" => "episode",
    "engagements" => "engagement",
    "episodes" => "episode",
    "feeds" => "podcast",
    "follows" => "follow",
    "gigs" => "gig",
    "likes" => "like",
    "personas" => "persona",
    "podcasts" => "podcast",
    "recommendations" => "recommendation",
    "subscriptions" => "subscription",
    "users" => "user"
  }

  @explanations [
    {"introduction", "Introduction"},
    {"pagination", "Pagination"},
    {"etag", "ETag"},
    {"errors", "Errors"},
    {"token", "Login and token"},
    {"examples", "Examples with a token"},
    {"endpoints", "All endpoints"}
  ]

  def mount(params, _session, socket) do
    spec = ApiSpec.spec()
    groups = Docs.endpoints(spec)
    section = params["section"]

    if section not in [nil, "objects" | Enum.map(groups, &elem(&1, 0))] do
      raise Ecto.NoResultsError, queryable: "sections of the API documentation"
    end

    {:ok,
     assign(socket,
       page_title: page_title(section),
       section: section,
       explanations: @explanations,
       url: hd(spec.servers).url <> "/jsonapi",
       groups: groups,
       objects: Docs.objects(spec)
     ), temporary_assigns: [groups: [], objects: []]}
  end

  def render(assigns) do
    ~H"""
    <div lang="en" class="py-4 lg:grid lg:grid-cols-[minmax(0,1fr)_18rem] lg:gap-6">
      <nav
        aria-label="Table of contents"
        class="mb-6 text-sm lg:order-last lg:sticky lg:top-4 lg:self-start lg:max-h-[calc(100vh-2rem)] lg:overflow-y-auto"
      >
        <Panel.render heading="Contents" purpose="info" content_class="p-4 space-y-1">
          <.toc_page section={nil} current={@section} entries={@explanations} />
          <.toc_page
            :for={{tag, endpoints} <- @groups}
            section={tag}
            current={@section}
            entries={Enum.map(endpoints, &{&1.id, &1.summary})}
          />
          <.toc_page
            section="objects"
            current={@section}
            entries={Enum.map(@objects, &{object_id(&1.name), &1.name})}
          />
        </Panel.render>
      </nav>

      <div class="space-y-6">
        <h1 class="text-3xl">{page_title(@section)}</h1>
        <.overview
          :if={@section == nil}
          explanations={@explanations}
          url={@url}
          groups={@groups}
        />
        <.objects :if={@section == "objects"} objects={@objects} />
        <Panel.render
          :for={{tag, endpoints} <- @groups}
          :if={tag == @section}
          heading="Endpoints"
          purpose={purpose(tag)}
          content_class="px-4 divide-y divide-base-300"
        >
          <.endpoint :for={endpoint <- endpoints} endpoint={endpoint} />
        </Panel.render>
      </div>
    </div>
    """
  end

  attr :explanations, :list, required: true
  attr :url, :string, required: true
  attr :groups, :list, required: true

  defp overview(assigns) do
    ~H"""
    <Panel.render
      :for={{id, title} <- @explanations}
      id={id}
      heading={title}
      purpose="info"
      class="scroll-mt-4"
      content_class="p-4"
    >
      <div :if={id != "endpoints"} class="prose max-w-none">
        {markdown(explanation(id, @url))}
      </div>
      <div :if={id == "endpoints"} class="overflow-x-auto">
        <table class="table table-sm">
          <tbody :for={{tag, endpoints} <- @groups}>
            <tr>
              <th colspan="3" class="pt-4">
                <.link navigate={section_path(tag)} class="underline hover:text-primary">
                  {section_title(tag)}
                </.link>
              </th>
            </tr>
            <tr :for={endpoint <- endpoints}>
              <td class="w-20"><.method method={endpoint.method} /></td>
              <td><code>{endpoint.path}</code></td>
              <td>
                <.link
                  navigate={section_path(tag, endpoint.id)}
                  class="underline hover:text-primary"
                >
                  {endpoint.summary}
                </.link>
              </td>
            </tr>
          </tbody>
        </table>
      </div>
    </Panel.render>
    """
  end

  attr :objects, :list, required: true

  defp objects(assigns) do
    ~H"""
    <Panel.render
      heading="Objects"
      purpose="info"
      content_class="px-4 divide-y divide-base-300"
    >
      <p class="py-4">
        The attributes of all objects in <code>data</code>
        and <code>included</code>. Any of them can be <code>null</code>. The objects whose
        name starts with "Plain" are the shorter form used in <code>included</code>.
      </p>
      <section :for={object <- @objects} id={object_id(object.name)} class="py-4 scroll-mt-4">
        <h2 class="text-lg font-semibold">{object.name}</h2>
        <p class="text-sm">
          <code>type</code>: <code>{object.type}</code>
          <span :if={object.relationships != []}>
            · relationships: {Enum.join(object.relationships, ", ")}
          </span>
        </p>
        <.fields fields={object.fields} />
      </section>
    </Panel.render>
    """
  end

  attr :section, :any, required: true, doc: "nil is the overview"
  attr :current, :any, required: true
  attr :entries, :list, required: true, doc: "`{id, title}`, shown for the current page only"

  defp toc_page(assigns) do
    ~H"""
    <div>
      <.link
        navigate={section_path(@section)}
        aria-current={@section == @current && "page"}
        class={[
          "block py-0.5 hover:underline hover:text-primary",
          @section == @current && "font-semibold"
        ]}
      >
        {section_title(@section)}
      </.link>
      <ul :if={@section == @current} class="ml-3 mb-2">
        <li :for={{id, title} <- @entries}>
          <a href={"##{id}"} class="block py-0.5 hover:underline hover:text-primary">{title}</a>
        </li>
      </ul>
    </div>
    """
  end

  attr :method, :string, required: true

  defp method(assigns) do
    ~H"""
    <span class={["badge badge-outline", method_class(@method)]}>{@method}</span>
    """
  end

  attr :endpoint, :map, required: true

  defp endpoint(assigns) do
    ~H"""
    <section id={@endpoint.id} class="py-5 space-y-3 scroll-mt-4">
      <h2 class="text-lg font-semibold">{@endpoint.summary}</h2>
      <p class="flex flex-wrap items-center gap-2">
        <.method method={@endpoint.method} />
        <code class="break-all">{@endpoint.path}</code>
        <.link
          :if={@endpoint.token?}
          navigate={section_path(nil, "token")}
          class="badge badge-outline badge-warning"
        >
          needs a token
        </.link>
        <span :if={!@endpoint.token?} class="text-sm text-base-content/70">no token needed</span>
      </p>

      <div :if={@endpoint.description} class="prose max-w-none">
        {markdown(@endpoint.description)}
      </div>

      <div :if={@endpoint.parameters != []}>
        <h3 class="font-semibold">Parameters</h3>
        <.fields fields={@endpoint.parameters} mark_required />
      </div>

      <div :if={@endpoint.body}>
        <h3 class="font-semibold">Request body</h3>
        <p class="text-sm">as {Enum.join(@endpoint.body.media_types, " or ")}</p>
        <.fields fields={@endpoint.body.fields} mark_required />
      </div>

      <div>
        <h3 class="font-semibold">Responses</h3>
        <.response
          :for={response <- @endpoint.responses}
          response={response}
          paginated={@endpoint.paginated?}
        />
      </div>

      <div>
        <h3 class="font-semibold">Example</h3>
        <div class="prose max-w-none"><pre class="mt-1"><code>{@endpoint.curl}</code></pre></div>
      </div>
    </section>
    """
  end

  attr :response, :map, required: true
  attr :paginated, :boolean, required: true

  defp response(assigns) do
    ~H"""
    <div class="mt-2">
      <div class="flex items-baseline gap-2">
        <span class={[
          "badge badge-outline",
          if(@response.error?, do: "badge-error", else: "badge-success")
        ]}>
          {@response.status}
        </span>
        <div class="prose max-w-none">{markdown(@response.description)}</div>
        <.link
          :if={@response.error?}
          navigate={section_path(nil, "errors")}
          class="text-sm underline hover:text-primary"
        >
          error format
        </.link>
      </div>
      <p :for={{name, description} <- @response.headers} class="mt-1 text-sm">
        Header <code>{name}</code>: {description}
      </p>
      <p :if={@response.object} class="mt-1 text-sm">
        <code>data</code>: {if @response.list?, do: "a list of", else: "one"}
        <.object_link name={@response.object} />
        <span :if={@response.included != []}>
          · <code>included</code>:
          <%= for {name, index} <- Enum.with_index(@response.included, 1) do %>
            <.object_link name={name} comma={index < length(@response.included)} />
          <% end %>
        </span>
        <span :if={@paginated}>· <code>links</code> to the other pages</span>
      </p>
      <details :if={@response.fields != []} class="mt-1">
        <summary class="text-sm cursor-pointer">Fields of {@response.object}</summary>
        <.fields fields={@response.fields} />
      </details>
    </div>
    """
  end

  attr :name, :string, required: true
  attr :comma, :boolean, default: false

  defp object_link(assigns) do
    ~H"""
    <.link
      navigate={section_path("objects", object_id(@name))}
      class="underline hover:text-primary"
      phx-no-format
    >{@name}</.link>{if @comma,
      do: ","}
    """
  end

  attr :fields, :list, required: true
  attr :mark_required, :boolean, default: false

  defp fields(assigns) do
    ~H"""
    <div class="overflow-x-auto">
      <table class="table table-sm">
        <thead>
          <tr>
            <th class="w-1/4">Name</th>
            <th class="w-1/4">Type</th>
            <th>Description</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={field <- @fields}>
            <td class="align-top">
              <code>{field.name}</code>
              <span :if={@mark_required and field.required} class="text-error">required</span>
            </td>
            <td class="align-top">{field.type}</td>
            <td class="align-top">{markdown(field.description)}</td>
          </tr>
        </tbody>
      </table>
    </div>
    """
  end

  defp page_title(nil), do: "API documentation"
  defp page_title(section), do: "API documentation: " <> section_title(section)

  defp section_title(nil), do: "Overview"
  defp section_title("opml"), do: "OPML"
  defp section_title(section), do: String.capitalize(section)

  defp section_path(section, id \\ nil) do
    Enum.join(["/docs/api" | List.wrap(section)], "/") <> if(id, do: "#" <> id, else: "")
  end

  defp object_id(name), do: "object-" <> name

  defp purpose(tag), do: Map.get(@purposes, tag, "default")

  defp method_class("GET"), do: "badge-info"
  defp method_class("DELETE"), do: "badge-error"
  defp method_class(_method), do: "badge-success"

  defp explanation("introduction", url) do
    """
    With the API you can read the public data of Panoptikum, and with a token also your own: \
    likes, follows, subscriptions, personas and more. All endpoints start with `#{url}`.

    Responses follow the [JSON:API](https://jsonapi.org) format: the requested object is in `data`, \
    the objects belonging to it are in `included`, with a link and their most important attributes. \
    A good starting point is the tree of categories: follow the links from there and you can explore \
    all public data.

    Requests don't follow JSON:API: send their parameters at the top level, as form data or as JSON, \
    without a surrounding `data` object.

    Times are in UTC, without an offset: `2026-12-30T14:15:00`.

    **This page is being built up and doesn't describe all endpoints yet.** The complete list is \
    still [here](#{PanWeb.Blog.url("/api/")}). The machine-readable version of this page is an \
    [OpenAPI 3 document](#{url}/openapi.json).
    """
  end

  defp explanation("pagination", url) do
    """
    Long lists come in pages. This applies to lists of objects, and also to the episodes of a podcast, \
    the podcasts of a category and the gigs of a persona.

    - `page[number]` is the page, starting at 1, which is also the default.
    - `page[size]` is the number of items per page, 10 by default and 1000 at most.

    The `links` of the response contain `self`, `first`, `prev`, `next` and `last`, each only if there \
    is such a page.

    curl needs the option `-g` here, otherwise it takes the square brackets for a pattern of its own:

    ```
    curl -g "#{url}/podcasts?page[number]=2&page[size]=50"
    ```
    """
  end

  defp explanation("etag", url) do
    """
    The response for a single podcast has an `ETag` header with the MD5 hash of the content. If you \
    fetch a podcast regularly, store the hash and send a HEAD request first. As long as the hash is \
    the same, there is nothing new; only if it changed, send the GET request.

    ```
    curl --head "#{url}/podcasts/1"
    ```
    """
  end

  defp explanation("errors", _url) do
    """
    Errors have a fitting HTTP status and a list of `errors` instead of `data`:

    ```
    {"jsonapi": {"version": "1.0"},
     "errors": [{"title": "Nothing found",
                 "status": 404,
                 "code": 404,
                 "detail": "No matching podcasts found in the data base."}]}
    ```

    With status 422 (invalid parameters) there is one error per problem, and `source.pointer` names \
    the parameter, for example `/data/attributes/bot-check`.
    """
  end

  defp explanation("token", url) do
    """
    To change something or to read your own data, you need a token. You get one for the username and \
    the password of your Panoptikum account:

    ```
    curl --data-urlencode "username=janedoe" \\
      --data-urlencode "password=a-long-secret" \\
      "#{url}/login"
    ```

    The token is in `data.attributes.token` of the response and also in its `token` header. \
    `/get_token` does the same as `/login`. The token is valid for one hour, then get a new one. \
    There is no session, so there is no logout either. You can use several tokens at the same time, \
    for example on different devices.

    The email address of the account has to be verified: click the link in the email you got after \
    signing up. Until then you get an error instead of a token.

    Send the token in the `Authorization` header:

    ```
    curl -H "Authorization: Bearer $TOKEN" "#{url}/pan/users/my"
    ```

    The token can't be sent as a parameter, because parameters of GET requests end up in log files. \
    If it is missing, invalid or too old, the response has status 401.

    **Treat the token like your password.** Whoever has it can change your password within the hour, \
    even if you got a new token in the meantime. So don't store it unencrypted and don't pass it on.
    """
  end

  defp explanation("examples", url) do
    """
    The examples expect the token in the shell variable `TOKEN`.

    Like a podcast, or take the like back if you already like it:

    ```
    curl -H "Authorization: Bearer $TOKEN" \\
      --data "podcast_id=1" \\
      "#{url}/pan/likes/toggle"
    ```

    Upload a file, here an OPML file with your podcasts:

    ```
    curl -H "Authorization: Bearer $TOKEN" \\
      -F "upload=@/full/path/to/podcasts.opml" \\
      "#{url}/pan/opmls"
    ```

    Delete this file again, with the `id` from the response to the upload:

    ```
    curl -X DELETE -H "Authorization: Bearer $TOKEN" \\
      "#{url}/pan/opmls/42"
    ```
    """
  end
end
