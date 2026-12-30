defmodule PanWeb.Admin.ModerationGrid do
  use PanWeb, :live_component
  alias PanWeb.Admin.DataTable
  alias PanWeb.Admin.Pagination
  alias PanWeb.Admin.PerPageLink
  alias PanWeb.Admin.QueryBuilder
  alias PanWeb.Admin.Tools

  def mount(socket) do
    {:ok,
     assign(socket,
       records: [],
       per_page: 20,
       path_helper: nil,
       class: nil,
       color_class: "bg-primary text-primary-content",
       selected_records: [],
       search_options: %{},
       page: 1,
       search_mode: :contains,
       sort_by: :id,
       sort_order: :asc,
       primary_key: [],
       nr_of_pages: -1,
       nr_of_unfiltered: nil,
       nr_of_filtered: -1
     )}
  end

  def update(%{count: :now}, socket) do
    search_criteria = [
      search: %{
        options: socket.assigns.search_options,
        filter: socket.assigns.search_filter,
        mode: socket.assigns.search_mode,
        hide: true
      }
    ]

    socket =
      assign_new(socket, :nr_of_unfiltered, fn ->
        QueryBuilder.count_unfiltered(socket.assigns.model)
      end)

    nr_of_filtered = QueryBuilder.count_filtered(socket.assigns.model, search_criteria)
    nr_of_pages = round(nr_of_filtered / socket.assigns.per_page + 0.5)

    {:ok, assign(socket, nr_of_filtered: nr_of_filtered, nr_of_pages: nr_of_pages)}
  end

  def update(assigns, socket) do
    # merge first: a partial send_update/2 (e.g. just refreshing search_filter
    # and resetting records to force a reload) only carries the keys it's
    # changing, not the full prop set — reading straight off `assigns` instead
    # of `socket.assigns` here crashes the whole LiveView the moment any
    # caller does a delta-only send_update.
    socket = assign(socket, assigns)
    primary_key = socket.assigns.model.__schema__(:primary_key)

    socket =
      socket
      |> assign(primary_key: primary_key)
      |> derive_and_assign_sort_by(assigns)

    socket = if socket.assigns.records == [], do: get_records(socket), else: socket
    {:ok, socket}
  end

  defp derive_and_assign_sort_by(socket, assigns) do
    if Map.has_key?(assigns, :cols) do
      socket |> assign(sort_by: hd(assigns.cols)[:field])
    else
      socket
    end
  end

  def handle_event("per_page", %{"delta" => delta}, socket) do
    socket =
      assign(socket, per_page: socket.assigns.per_page + String.to_integer(delta))
      |> get_records

    {:noreply, socket}
  end

  def handle_event("search", %{"search" => search}, socket) do
    [column_string | _] = Map.keys(search)
    column = String.to_atom(column_string)
    search_options = Map.merge(socket.assigns.search_options, %{column => search[column_string]})

    socket =
      assign(socket,
        page: 1,
        search_options: search_options
      )
      |> get_records

    {:noreply, socket}
  end

  def handle_event("sort", %{"sort-by" => sort_by, "sort-order" => sort_order}, socket) do
    socket =
      assign(socket,
        sort_by: String.to_atom(sort_by),
        sort_order: String.to_atom(sort_order)
      )
      |> get_records

    {:noreply, socket}
  end

  def handle_event("paginate", %{"page" => page}, socket) do
    socket =
      assign(socket, page: String.to_integer(page))
      |> get_records

    {:noreply, socket}
  end

  def handle_event("set_search_mode", %{"search_mode" => search_mode}, socket) do
    socket =
      assign(socket, search_mode: String.to_existing_atom(search_mode))
      |> get_records

    {:noreply, socket}
  end

  # Toggles selection of every currently displayed (paginated) record —
  # if all of them are already selected, deselects just those; otherwise
  # adds any not-yet-selected ones. Selections made on other pages are
  # left untouched.
  def handle_event("select_all", _, socket) do
    primary_key = socket.assigns.primary_key
    displayed_keys = Enum.map(socket.assigns.records, &record_selection_key(&1, primary_key))
    selected_records = socket.assigns.selected_records

    all_displayed_selected? =
      displayed_keys != [] and Enum.all?(displayed_keys, &Enum.member?(selected_records, &1))

    selected_records =
      if all_displayed_selected? do
        Enum.reject(selected_records, &Enum.member?(displayed_keys, &1))
      else
        Enum.uniq(selected_records ++ displayed_keys)
      end

    {:noreply, assign(socket, selected_records: selected_records)}
  end

  def handle_event("select", %{"id" => id}, socket) do
    toggle_selected(socket, %{id: String.to_integer(id)})
  end

  def handle_event("select", %{"one" => one, "two" => two}, socket) do
    [first_column, second_column] = socket.assigns.primary_key

    clicked_record = %{
      first_column => String.to_integer(one),
      second_column => String.to_integer(two)
    }

    toggle_selected(socket, clicked_record)
  end

  def handle_event("show_episodes", _, socket) do
    send(self(), {:show_episodes, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("show_feeds", _, socket) do
    send(self(), {:show_feeds, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("edit_podcast", _, socket) do
    send(self(), {:edit_podcast, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("edit_episode", _, socket) do
    send(self(), {:edit_episode, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("edit_feed", _, socket) do
    send(self(), {:edit_feed, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("show_in_frontend", _, socket) do
    send(self(), {:show_in_frontend, first_selected_id(socket)})
    {:noreply, socket}
  end

  def handle_event("remove_from_moderation", _, socket) do
    send(self(), {:remove_from_moderation, first_selected_id(socket)})
    {:noreply, assign(socket, selected_records: [])}
  end

  defp first_selected_id(socket) do
    hd(socket.assigns.selected_records).id
  end

  defp toggle_selected(socket, clicked_record) do
    selected_records = socket.assigns.selected_records

    selected_records =
      if Enum.member?(selected_records, clicked_record) do
        List.delete(selected_records, clicked_record)
      else
        [clicked_record | selected_records]
      end

    {:noreply, assign(socket, selected_records: selected_records)}
  end

  defp record_selection_key(record, primary_key) do
    if length(primary_key) == 2 do
      [first_column, second_column] = primary_key

      %{
        first_column => Map.get(record, first_column),
        second_column => Map.get(record, second_column)
      }
    else
      %{id: record.id}
    end
  end

  def get_records(socket) do
    records =
      QueryBuilder.load(socket.assigns.model, criteria(socket.assigns), socket.assigns.cols)

    send(self(), {:count, id: socket.assigns.id, module: __MODULE__})
    assign(socket, records: records)
  end

  def criteria(assigns) do
    [
      paginate: %{page: assigns.page, per_page: assigns.per_page},
      sort: %{by: assigns.sort_by, order: assigns.sort_order},
      search: %{
        options: assigns.search_options,
        filter: assigns.search_filter,
        mode: assigns.search_mode,
        hide: true
      }
    ]
  end

  def render(assigns) do
    ~H"""
    <div id={@id}>
      <div class={["my-2 sm:m-4 border border-base-300 rounded shadow-lg", @class]}>
        <h1 class={["p-1 border border-t-rounded border-base-content/30 text-center
                    font-mono font-semibold rounded-t", @color_class]}>
          {@heading}
        </h1>

        <div class="flex flex-col sm:flex-row justify-start bg-base-200 border-b border-base-300 items-center">
          <div class="sm:border-r border-base-300 flex">
            <button
              :if={:show_episodes in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="show_episodes"
              phx-target={@myself}
            >
              🔍 {dgettext("moderation", "List of Episodes")}
            </button>

            <button
              :if={:show_feeds in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="show_feeds"
              phx-target={@myself}
            >
              🔍 {dgettext("moderation", "List of Feeds")}
            </button>

            <button
              :if={:edit_podcast in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="edit_podcast"
              phx-target={@myself}
            >
              ✏️ {dgettext("moderation", "Edit Podcast")}
            </button>

            <button
              :if={:edit_episode in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="edit_episode"
              phx-target={@myself}
            >
              ✏️ {dgettext("moderation", "Edit Episode")}
            </button>

            <button
              :if={:edit_feed in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="edit_feed"
              phx-target={@myself}
            >
              ✏️ {dgettext("moderation", "Edit Feed")}
            </button>

            <button
              :if={:show_in_frontend in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="show_in_frontend"
              phx-target={@myself}
            >
              🔍 {dgettext("moderation", "Show in Frontend")}
            </button>

            <button
              :if={:remove_from_moderation in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              data-confirm={dgettext("moderation", "Remove this podcast from your moderation?")}
              phx-click="remove_from_moderation"
              phx-target={@myself}
            >
              🗑️ {dgettext("moderation", "Remove from Moderation")}
            </button>
          </div>

          <div :if={:number_of_records in @buttons} class="px-4 sm:border-r border-base-300">
            <PerPageLink.render delta="-5" click="per_page" target={@myself} />
            <PerPageLink.render delta="-3" click="per_page" target={@myself} />
            <PerPageLink.render delta="-1" click="per_page" target={@myself} />
            <span class="hidden sm:inline">{dgettext("moderation", "Records")}</span>
            <PerPageLink.render delta="+1" click="per_page" target={@myself} />
            <PerPageLink.render delta="+3" click="per_page" target={@myself} />
            <PerPageLink.render delta="+5" click="per_page" target={@myself} />
          </div>

          <.form
            :if={:search in @buttons}
            for={%{}}
            as={:search_mode}
            id={"#{@id}-search-mode"}
            phx-auto-recover="ignore"
            phx-change="set_search_mode"
            phx-target={@myself}
            class="px-2 sm:border-r border-base-300 flex items-center gap-1"
          >
            <label class="text-sm">🔍 {dgettext("moderation", "Search mode")}</label>
            <select name="search_mode" class="border border-base-300 rounded px-1 py-0.5 text-sm">
              <option value="exact" selected={@search_mode == :exact}>
                {dgettext("moderation", "exact")}
              </option>
              <option value="starts_with" selected={@search_mode == :starts_with}>
                {dgettext("moderation", "starts with")}
              </option>
              <option value="ends_with" selected={@search_mode == :ends_with}>
                {dgettext("moderation", "ends with")}
              </option>
              <option value="contains" selected={@search_mode == :contains}>
                {dgettext("moderation", "contains")}
              </option>
            </select>
          </.form>
        </div>

        <Pagination.render
          :if={:pagination in @buttons}
          class="pl-2 border-b border-base-300 rounded-b bg-base-200"
          click="paginate"
          target={@myself}
          page={@page}
          per_page={@per_page}
          nr_of_pages={@nr_of_pages}
          nr_of_unfiltered={Map.get(assigns, :nr_of_unfiltered)}
          nr_of_filtered={@nr_of_filtered}
        />

        <DataTable.render
          id={"index_table-#{@id}"}
          sort="sort"
          select_all="select_all"
          select="select"
          search="search"
          target={@myself}
          cols={@cols}
          model={@model}
          primary_key={@primary_key}
          records={@records}
          selected_records={@selected_records}
          path_helper={@path_helper}
          sort_by={@sort_by}
          sort_order={@sort_order}
          buttons={@buttons}
          search_mode={@search_mode}
          hide_filtered={true}
          search_options={@search_options}
          search_filter={@search_filter}
        />
      </div>
    </div>
    """
  end
end
