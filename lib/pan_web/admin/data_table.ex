defmodule PanWeb.Admin.DataTable do
  use PanWeb, :html

  alias PanWeb.Admin.SortLink
  alias PanWeb.Admin.GridPresenterWithDetails
  require Integer

  # PanWeb.Journal's :after column (the "new value" side of a before/after
  # audit entry) is wider than a plain text column deserves by type alone —
  # sized by field name rather than type so it doesn't widen every other
  # Ecto.EctoText column in the app.
  defp width(%{field: :after}), do: "32rem"
  defp width(%{type: :id}), do: "6rem"
  defp width(%{type: Ecto.UUID}), do: "4rem"
  defp width(%{type: :integer}), do: "4rem"
  defp width(%{type: :float}), do: "5rem"
  defp width(%{type: :date}), do: "6rem"
  defp width(%{type: :datetime}), do: "12rem"
  defp width(%{type: :naive_datetime}), do: "12rem"
  defp width(%{type: :string}), do: "16rem"
  defp width(%{type: Ecto.EctoText}), do: "16rem"
  defp width(%{type: :boolean}), do: "4rem"
  # Fallback for any Ecto type not explicitly sized above — keeps an
  # unanticipated field type from crashing the whole table render.
  defp width(%{}), do: "8rem"

  defp dyed?(record, assigns) do
    if assigns.search_filter != {} do
      {column, value_s} = assigns.search_filter
      !assigns.hide_filtered && associated?(record, column, value_s)
    else
      false
    end
  end

  defp associated?(record, column, values) when is_list(values) do
    Map.get(record, column) in values
  end

  defp associated?(record, column, value) when is_integer(value) do
    Map.get(record, column) == value
  end

  defp selected?(record, selected_records) do
    Enum.any?(selected_records, &all_keys_matching?(record, &1))
  end

  defp all_keys_matching?(record, selected_record) do
    Enum.all?(Map.keys(selected_record), &(Map.get(record, &1) == Map.get(selected_record, &1)))
  end

  attr :id, :string, default: nil
  attr :cols, :list, required: true
  attr :sort_by, :atom, default: :id
  attr :sort_order, :atom, default: :asc
  attr :buttons, :list, required: true
  attr :model, :any, required: true
  attr :search_options, :map, default: %{}
  attr :search_mode, :atom, default: :contains
  attr :hide_filtered, :boolean, default: true
  attr :records, :list, default: []
  attr :path_helper, :atom, default: nil
  attr :sort, :string, required: true
  attr :select, :string, required: true
  attr :search, :string, required: true
  attr :select_all, :string, required: true
  attr :search_filter, :any, default: {}
  attr :selected_records, :list, default: []
  attr :primary_key, :list, default: [:id]
  attr :target, :any, required: true

  def render(assigns) do
    ~H"""
    <div
      class="m-1 pb-1 grid bg-base-200 gap-0.5 overflow-x-auto border border-base-200"
      style={"grid-template-columns: 6rem #{Enum.map(@cols, &width/1) |> Enum.join(" ")};"}
    >
      <div class="bg-base-100 italic grid place-content-center text-sm text-center px-1">
        <input
          :if={@records != []}
          type="checkbox"
          class="my-1.5"
          checked={Enum.all?(@records, &selected?(&1, @selected_records))}
          phx-click={@select_all}
          phx-target={@target}
          title={dgettext("moderation", "Select all displayed")}
        />
      </div>
      <div
        :for={column <- @cols}
        class="bg-base-100 italic grid place-content-center text-sm text-center hyphens-auto [overflow-wrap:anywhere]"
      >
        <SortLink.render
          click={@sort}
          target={@target}
          sort_by={@sort_by}
          sort_order={@sort_order}
          field={column.field}
        >
          {column.label}
        </SortLink.render>
      </div>

      <div
        :if={:search in @buttons}
        class="bg-base-300 text-center p-1 italic text-sm"
      >
        {dgettext("moderation", "Search →")}
      </div>

      <div
        :for={column <- @cols}
        :if={:search in @buttons}
        class={["bg-base-300 p-1", if(column.type == :integer, do: "text-right")]}
      >
        <.form
          :if={
            column[:searchable] &&
              column.field not in @model.__schema__(:redact_fields)
          }
          for={%{}}
          as={:search}
          id={"#{@id}-search-#{column.field}"}
          phx-auto-recover="ignore"
          phx-change={@search}
          phx-target={@target}
          autocomplete="off"
          onkeydown="return event.key != 'Enter';"
        >
          <input
            type="text"
            name={"search[#{column.field}]"}
            value={@search_options[column.field]}
            class="p-0.5 w-full"
            autofocus="autofocus"
            autocomplete="off"
            phx-debounce="300"
          />
        </.form>
      </div>

      <%= for {record, index} <- @records |> Enum.with_index do %>
        <div class={[
          "text-center",
          if(Integer.is_odd(index) && !dyed?(record, assigns), do: "bg-base-300"),
          if(Integer.is_even(index) && !dyed?(record, assigns), do: "bg-base-100"),
          if(dyed?(record, assigns), do: "bg-warning/25")
        ]}>
          <input
            :if={Map.has_key?(record, :id)}
            type="checkbox"
            class="my-1.5"
            checked={selected?(record, @selected_records)}
            phx-click={@select}
            phx-target={@target}
            phx-value-id={record.id}
          />

          <input
            :if={length(@primary_key) == 2}
            type="checkbox"
            class="my-1.5"
            checked={selected?(record, @selected_records)}
            phx-click={@select}
            phx-target={@target}
            phx-value-one={Map.get(record, hd(@primary_key))}
            phx-value-two={Map.get(record, hd(tl(@primary_key)))}
          />
        </div>

        <GridPresenterWithDetails.render
          :for={column <- @cols}
          presenter={column[:presenter]}
          record={record}
          field={column.field}
          type={column.type}
          index={index}
          model={@model}
          dye={dyed?(record, assigns)}
        />
      <% end %>
    </div>
    """
  end
end
