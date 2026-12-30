defmodule PanWeb.Admin.IndexGrid do
  use PanWeb, :live_component
  alias PanWeb.Endpoint
  alias PanWeb.Admin.Naming
  alias PanWeb.Admin.Tools
  alias PanWeb.Admin.QueryBuilder
  alias PanWeb.Admin.PerPageLink
  alias PanWeb.Admin.Pagination
  alias PanWeb.Admin.DataTable
  alias PanWeb.Router.Helpers, as: Routes
  alias Pan.Repo

  def mount(socket) do
    {:ok,
     assign(socket,
       records: [],
       selected_records: [],
       request_confirmation: false,
       search_options: %{},
       search_filter: {},
       second_search_filter: {},
       per_page: 20,
       page: 1,
       search_mode: :contains,
       hide_filtered: true,
       sort_by: :id,
       sort_order: :asc,
       primary_key: [],
       nr_of_pages: -1,
       nr_of_filtered: -1,
       color_class: "bg-primary text-primary-content",
       class: "",
       path_helper: nil
     )}
  end

  def update(%{count: :now}, socket) do
    search_criteria = [
      search: %{
        options: socket.assigns.search_options,
        filter: socket.assigns.search_filter,
        mode: socket.assigns.search_mode,
        hide: socket.assigns.hide_filtered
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
    primary_key = assigns.model.__schema__(:primary_key)

    socket =
      assign(socket, assigns)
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

  def handle_event("toggle_hide_filtered", _, socket) do
    socket =
      socket
      |> assign(hide_filtered: !socket.assigns.hide_filtered)
      |> get_records

    {:noreply, socket}
  end

  # Deletes every selected record, not just the first — selection itself
  # already supported multiple rows (checkboxes, :nonzero-gated Link/
  # Unlink), delete was the one action still only ever acting on hd/1.
  def handle_event("delete", _, socket) do
    model = socket.assigns.model
    primary_key = socket.assigns.primary_key
    path_helper = socket.assigns.path_helper

    try do
      Enum.each(socket.assigns.selected_records, fn selected_record ->
        record = resolve_selected_record(model, selected_record, primary_key)
        QueryBuilder.delete(model, record)
      end)

      socket = assign(socket, selected_records: [], request_confirmation: false)
      {:noreply, get_records(socket)}
    rescue
      e in Postgrex.Error ->
        %Postgrex.Error{postgres: %{message: message}} = e

        index_path =
          Naming.path(%{socket: socket, model: model, action: :index, path_helper: path_helper})

        socket =
          put_flash(socket, :error, message)
          |> push_navigate(to: index_path)

        {:noreply, socket}
    end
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

  def handle_event("show", _, socket) do
    selected_record = hd(socket.assigns.selected_records)
    resource = Phoenix.Naming.resource_name(socket.assigns.model)

    if Map.has_key?(selected_record, :id) do
      id = selected_record |> Map.get(:id)
      show_path = Routes.databrowser_path(socket, :show, resource, id)
      {:noreply, push_navigate(socket, to: show_path)}
    else
      [first_column, second_column] = socket.assigns.primary_key

      show_mediating_path =
        Routes.databrowser_path(
          socket,
          :show_mediating,
          resource,
          first_column,
          selected_record[first_column],
          second_column,
          selected_record[second_column]
        )

      {:noreply, push_navigate(socket, to: show_mediating_path)}
    end
  end

  def handle_event("show_frontend", _, socket) do
    selected_record = hd(socket.assigns.selected_records)

    if Map.has_key?(selected_record, :id) do
      path_helper = socket.assigns.path_helper
      id = selected_record |> Map.get(:id)
      show_path = Function.capture(Routes, path_helper, 3).(Endpoint, :show, id)
      {:noreply, push_navigate(socket, to: show_path)}
    else
      # No frontend page exists for a mediating (composite-key) record —
      # this button is never paired with such a model in practice, but
      # handle_event/3 must still return a valid tuple either way.
      {:noreply, socket}
    end
  end

  def handle_event("edit", _, socket) do
    selected_record = hd(socket.assigns.selected_records)
    resource = Phoenix.Naming.resource_name(socket.assigns.model)

    if Map.has_key?(selected_record, :id) do
      id = selected_record.id
      edit_path = Routes.databrowser_path(socket, :edit, resource, id)
      {:noreply, push_navigate(socket, to: edit_path)}
    else
      [first_column, second_column] = socket.assigns.primary_key

      edit_mediating_path =
        Routes.databrowser_path(
          socket,
          :edit_mediating,
          resource,
          first_column,
          Map.get(selected_record, first_column),
          second_column,
          Map.get(selected_record, second_column)
        )

      {:noreply, push_navigate(socket, to: edit_mediating_path)}
    end
  end

  def handle_event("toggle_request_confirmation", _, socket) do
    {:noreply, assign(socket, request_confirmation: !socket.assigns.request_confirmation)}
  end

  def handle_event("link", _, socket) do
    selected_record_ids = Enum.map(socket.assigns.selected_records, & &1.id)
    QueryBuilder.set_belongs_to(socket.assigns, selected_record_ids)
    {:noreply, get_records(socket)}
  end

  def handle_event("unlink", _, socket) do
    selected_record_ids = Enum.map(socket.assigns.selected_records, & &1.id)
    QueryBuilder.clear_belongs_to(socket.assigns, selected_record_ids)
    {:noreply, get_records(socket)}
  end

  def handle_event("associate", _, socket) do
    selected_record_id = hd(socket.assigns.selected_records).id
    send(self(), {:associate_to, selected_record_id})
    {:noreply, socket}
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

  defp resolve_selected_record(model, selected_record, primary_key) do
    if Map.has_key?(selected_record, :id) do
      Repo.get!(model, selected_record.id)
    else
      [first_column, second_column] = primary_key

      QueryBuilder.read_by_values(model, %{
        first_column => selected_record[first_column],
        second_column => selected_record[second_column]
      })
    end
  end

  def get_records(socket) do
    records =
      QueryBuilder.load(socket.assigns.model, criteria(socket.assigns), socket.assigns.cols)

    send(self(), {:count, id: socket.assigns.id, module: __MODULE__})
    assign(socket, records: records)
  end

  def criteria(assigns) do
    search =
      if assigns.second_search_filter != {} do
        %{
          options: assigns.search_options,
          filter: assigns.search_filter,
          second_filter: assigns.second_search_filter,
          mode: assigns.search_mode,
          hide: assigns.hide_filtered
        }
      else
        %{
          options: assigns.search_options,
          filter: assigns.search_filter,
          mode: assigns.search_mode,
          hide: assigns.hide_filtered
        }
      end

    [
      paginate: %{page: assigns.page, per_page: assigns.per_page},
      sort: %{by: assigns.sort_by, order: assigns.sort_order},
      search: search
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
              :if={:show in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="show"
              phx-target={@myself}
            >
              🔍 {dgettext("moderation", "Show")}
            </button>

            <button
              :if={:show_frontend in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                          lg:px-2 lg:py-0 m-1 rounded
                          disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="show_frontend"
              phx-target={@myself}
            >
              🔍 {dgettext("moderation", "Show")}
            </button>

            <button
              :if={:edit in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="edit"
              phx-target={@myself}
            >
              🖊️ {dgettext("moderation", "Edit")}
            </button>

            <button
              :if={!@request_confirmation && :delete in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:nonzero, @selected_records |> length)}
              phx-click="toggle_request_confirmation"
              phx-target={@myself}
            >
              🗑️ {dgettext("moderation", "Delete")}
            </button>

            <div :if={@request_confirmation} class="px-2">
              {dngettext(
                "moderation",
                "Delete %{count} record?",
                "Delete %{count} records?",
                length(@selected_records)
              )}
              <button
                class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                            lg:px-2 lg:py-0 m-1 rounded
                            disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
                disabled={Tools.disabled?(:nonzero, @selected_records |> length)}
                phx-click="delete"
                phx-target={@myself}
              >
                {dgettext("moderation", "Yes")}
              </button>
              <button
                class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                             lg:px-2 lg:py-0 m-1 rounded
                             disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
                disabled={Tools.disabled?(:nonzero, @selected_records |> length)}
                phx-click="toggle_request_confirmation"
                phx-target={@myself}
              >
                {dgettext("moderation", "No")}
              </button>
            </div>

            <button
              :if={:link in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                           lg:px-2 lg:py-0 m-1 rounded
                           disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:nonzero, @selected_records |> length)}
              phx-click="link"
              phx-target={@myself}
            >
              🔗 {dgettext("moderation", "Link")}
            </button>

            <button
              :if={:link in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                          lg:px-2 lg:py-0 m-1 rounded
                          disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:nonzero, @selected_records |> length)}
              phx-click="unlink"
              phx-target={@myself}
            >
              ✂️ {dgettext("moderation", "Unlink")}
            </button>

            <button
              :if={:new_mediating in @buttons}
              class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5
                          lg:px-2 lg:py-0 m-1 rounded
                          disabled:opacity-50 disabled:bg-base-200 disabled:pointer-events-none"
              disabled={Tools.disabled?(:one, @selected_records |> length)}
              phx-click="associate"
              phx-target={@myself}
            >
              ↔️ {dgettext("moderation", "New association")}
            </button>

            <.link
              :if={:new in @buttons}
              navigate={Naming.path(%{model: @model, action: :new, path_helper: @path_helper})}
              class="border border-base-300 bg-base-100 hover:bg-base-200 py-0.5
                          lg:mr-2 px-2 lg:py-0 m-1 rounded sm:border-r"
            >🆕 {dgettext("moderation", "New")}</.link>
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

          <button
            :if={:assignment_filter in @buttons}
            phx-click="toggle_hide_filtered"
            phx-target={@myself}
            class="border border-base-300 bg-base-100 hover:bg-base-200 px-1 py-0.5 lg:px-2 lg:py-0 m-1 rounded"
          >
            {if @hide_filtered,
              do: dgettext("moderation", "Show unassigned"),
              else: dgettext("moderation", "Hide unassigned")}
          </button>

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
          hide_filtered={@hide_filtered}
          search_options={@search_options}
          search_filter={@search_filter}
        />
      </div>
    </div>
    """
  end
end
