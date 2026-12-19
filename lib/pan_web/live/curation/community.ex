defmodule PanWeb.Live.Curation.Community do
  use PanWeb, :live_view
  on_mount PanWeb.Live.AssignUserAndAdmin
  alias PanWeb.{Community, Curation}
  alias PanWeb.Component.CurationGrade
  alias PanWeb.Router.Helpers, as: Routes

  def mount(%{"id" => slug}, _session, socket) do
    community = Community.get_by_slug!(slug)
    permissions = Curation.permissions(socket.assigns.current_user_id, community.id)

    if permissions.read do
      {:ok,
       assign(socket, community: community, permissions: permissions, filter: :open, search: "")}
    else
      {:ok,
       socket
       |> put_flash(:error, dgettext("curation", "You are not a curator of this community."))
       |> redirect(to: Routes.curation_frontend_path(socket, :index))}
    end
  end

  defp fetch(%{assigns: assigns} = socket) do
    podcasts =
      Curation.overview(
        assigns.community,
        assigns.current_user_id,
        assigns.filter,
        assigns.search,
        assigns.sort
      )

    assign(socket, podcasts: podcasts)
  end

  @sort_fields %{"id" => :id, "title" => :title, "mine" => :mine}

  # The sort order lives in the URL (?sort=title&dir=desc), so it survives a reload;
  # unknown values fall back to the default: id, oldest first.
  def handle_params(params, _uri, socket) do
    sort =
      {Map.get(@sort_fields, params["sort"], :id),
       if(params["dir"] == "desc", do: :desc, else: :asc)}

    {:noreply, socket |> assign(sort: sort) |> fetch()}
  end

  # Only moderators and admins get to see podcasts that are done.
  def handle_event("filter", %{"search" => search} = params, socket) do
    filter =
      if socket.assigns.permissions.manage,
        do: Map.get(%{"done" => :done, "all" => :all}, params["filter"], :open),
        else: :open

    {:noreply, socket |> assign(search: search, filter: filter) |> fetch()}
  end

  def handle_event("toggle_open", %{"podcast_id" => podcast_id, "open" => open}, socket) do
    if socket.assigns.permissions.manage do
      Curation.set_open(
        socket.assigns.community,
        String.to_integer(podcast_id),
        open == "true",
        socket.assigns.current_user_id
      )
    end

    {:noreply, fetch(socket)}
  end

  def handle_event("remove", %{"podcast_id" => podcast_id}, socket) do
    if socket.assigns.permissions.manage do
      Curation.remove(
        socket.assigns.community,
        String.to_integer(podcast_id),
        socket.assigns.current_user_id
      )

      {:noreply,
       socket
       |> put_flash(:info, dgettext("curation", "Podcast removed from the community."))
       |> fetch()}
    else
      {:noreply, socket}
    end
  end

  def render(assigns) do
    ~H"""
    <div class="m-4">
      <h1 class="text-3xl">
        {dgettext("curation", "Curations in %{community}", community: @community.title)}
      </h1>

      <form id="curation-filter" phx-change="filter" phx-submit="filter" class="my-4 flex gap-4">
        <input
          type="text"
          name="search"
          value={@search}
          phx-debounce="300"
          autocomplete="off"
          placeholder={dgettext("curation", "Podcast title")}
          class="input input-bordered input-sm w-full max-w-md"
        />
        <select :if={@permissions.manage} name="filter" class="select select-bordered select-sm">
          <option value="open" selected={@filter == :open}>
            {dgettext("curation", "open for curation")}
          </option>
          <option value="done" selected={@filter == :done}>{dgettext("curation", "done")}</option>
          <option value="all" selected={@filter == :all}>{dgettext("curation", "all")}</option>
        </select>
      </form>

      <table class="table table-sm">
        <thead>
          <tr>
            <.sort_header field={:id} sort={@sort} community={@community}>
              {dgettext("curation", "ID")}
            </.sort_header>
            <.sort_header field={:title} sort={@sort} community={@community}>
              {dgettext("curation", "Podcast")}
            </.sort_header>
            <th>{dgettext("curation", "Grades")}</th>
            <.sort_header field={:mine} sort={@sort} community={@community}>
              {dgettext("curation", "Curated by me")}
            </.sort_header>
            <th :if={@permissions.manage}>{dgettext("curation", "Open for curation")}</th>
          </tr>
        </thead>
        <tbody>
          <tr :for={podcast <- @podcasts}>
            <td>{podcast.id}</td>
            <td>
              <.link
                navigate={Routes.curation_frontend_path(@socket, :podcast, @community, podcast.id)}
                class="underline hover:text-primary"
              >
                {podcast.title}
              </.link>
            </td>
            <td>
              <div class="flex flex-wrap gap-1">
                <CurationGrade.badge
                  :for={grade <- Curation.grades()}
                  :if={podcast.grades[to_string(grade)]}
                  grade={grade}
                  count={podcast.grades[to_string(grade)]}
                />
              </div>
            </td>
            <td>{if podcast.mine, do: "✓"}</td>
            <td :if={@permissions.manage}>
              <div class="flex flex-wrap gap-1">
                <button
                  phx-click="toggle_open"
                  phx-value-podcast_id={podcast.id}
                  phx-value-open={to_string(!podcast.open)}
                  data-confirm={
                    podcast.open &&
                      dgettext(
                        "curation",
                        "Mark this podcast as done? It disappears from the open list."
                      )
                  }
                  class={["btn btn-xs btn-outline whitespace-nowrap", podcast.open && "btn-success"]}
                >
                  {if podcast.open,
                    do: dgettext("curation", "open – mark done"),
                    else: dgettext("curation", "done – reopen")}
                </button>
                <button
                  :if={Curation.removal_suggested?(podcast.grades)}
                  phx-click="remove"
                  phx-value-podcast_id={podcast.id}
                  data-confirm={
                    dgettext(
                      "curation",
                      "Are you sure? This removes the podcast from the community. Its curations are kept and show up again if it is added back."
                    )
                  }
                  class="btn btn-xs btn-outline btn-error whitespace-nowrap"
                >
                  {dgettext("curation", "remove from community")}
                </button>
              </div>
            </td>
          </tr>
        </tbody>
      </table>

      <p :if={@podcasts == []} class="my-4">{dgettext("curation", "No podcasts.")}</p>
    </div>
    """
  end

  attr :field, :atom, required: true
  attr :sort, :any, required: true
  attr :community, :any, required: true
  slot :inner_block, required: true

  # A click on the current sort column reverses it, any other column starts ascending.
  defp sort_header(%{sort: {sort_field, dir}} = assigns) do
    active = sort_field == assigns.field

    assigns =
      assign(assigns,
        active: active,
        dir: dir,
        next_dir: if(active and dir == :asc, do: "desc", else: "asc")
      )

    ~H"""
    <th aria-sort={@active && if(@dir == :asc, do: "ascending", else: "descending")}>
      <.link
        patch={
          Routes.curation_frontend_path(PanWeb.Endpoint, :community, @community,
            sort: @field,
            dir: @next_dir
          )
        }
        class="whitespace-nowrap hover:text-primary"
      >
        {render_slot(@inner_block)}
        <span :if={@active} aria-hidden="true">{if @dir == :asc, do: "▲", else: "▼"}</span>
      </.link>
    </th>
    """
  end
end
