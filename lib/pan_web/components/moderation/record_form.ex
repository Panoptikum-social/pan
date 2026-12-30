defmodule PanWeb.Component.Moderation.RecordForm do
  use PanWeb, :live_component

  import PanWeb.CoreComponents

  alias Pan.Repo
  alias PanWeb.Admin.ColumnsFilter
  alias PanWeb.Admin.Naming
  alias PanWeb.Admin.QueryBuilder

  alias PanWeb.Component.Moderation.NumberField

  alias PanWeb.Components.Admin.{CheckBoxField, DateTimeSelect, TextAreaField, TextField}

  def update(assigns, socket) do
    columns = if assigns.cols == [], do: assigns.slot_columns, else: assigns.cols

    socket =
      assign(socket, assigns)
      |> assign(
        columns: columns,
        changeset: assigns.model.changeset(assigns.record) |> Map.put(:action, :insert)
      )

    {:ok, socket}
  end

  def module_name(model) do
    model
    |> to_string
    |> String.split(".")
    |> List.last()
  end

  def saved_message(model, :loaded),
    do: dgettext("moderation", "%{model} updated.", model: module_name(model))

  def saved_message(model, :built),
    do: dgettext("moderation", "%{model} created.", model: module_name(model))

  def handle_event("validate", params, socket) do
    model = socket.assigns.model
    resource = Phoenix.Naming.resource_name(model)

    changeset =
      model.changeset(socket.assigns.record, params[resource] || params)
      |> Map.put(:action, :insert)

    {:noreply, assign(socket, changeset: changeset)}
  end

  def handle_event("save", params, socket) do
    model = socket.assigns.model
    resource = Phoenix.Naming.resource_name(model)
    record_state = socket.assigns.record.__meta__.state
    record = socket.assigns.record
    changeset = model.changeset(record, params[resource] || params)

    response =
      case record_state do
        :loaded -> Repo.update(changeset)
        :built -> Repo.insert(changeset)
      end

    case response do
      {:ok, saved_record} ->
        QueryBuilder.update_index(model, saved_record, changeset.changes)
        send(self(), {:saved, %{message: saved_message(model, record_state)}})
        {:noreply, socket}

      {:error, %Ecto.Changeset{} = changeset} ->
        {:noreply, assign(socket, changeset: changeset)}
    end
  end

  attr :record, :map, required: true
  attr :model, :atom, required: true
  attr :cols, :list, default: []

  slot :slot_columns

  def render(assigns) do
    ~H"""
    <div class="m-2" id={@id}>
      <div class="flex justify-between items-end">
        <span class="flex items-end space-x-2 text-2xl">
          <div class="text-base-content/70 whitespace-nowrap">
            {dgettext("moderation", "Edit")} <span class="font-semibold">{module_name(@model)}</span>
          </div>
          <h1 class="max-w-5xl w-full truncate">
            {Naming.title_from_record(@record)}
          </h1>
        </span>
      </div>

      <.form
        for={@changeset}
        id={"#{@id}-form"}
        autocomplete="off"
        class="mt-4"
        phx-change="validate"
        phx-submit="save"
        phx-target={"#" <> @id}
      >
        <.error :if={!@changeset.valid?}>
          {dgettext("moderation", "This record is not valid. Please check the errors below!")}
        </.error>

        <div class="flex flex-col space-y-4 xl:space-y-0 xl:flex-row xl:space-x-4">
          <fieldset class="border border-base-300 bg-base-200 rounded-xl p-2">
            <legend class="px-4 border border-base-300 rounded-lg bg-base-100">
              {dgettext("moderation", "Numeric Fields")}
            </legend>
            <NumberField.render
              :for={column <- ColumnsFilter.number_columns(assigns)}
              name={column.field}
              label={column.label}
              value={Ecto.Changeset.get_field(@changeset, column.field)}
              redact={@model.__schema__(:redact_fields) |> Enum.member?(column.field)}
            />
          </fieldset>
          <fieldset class="border border-base-300 bg-base-200 rounded-xl p-2">
            <legend class="px-4 border border-base-300 rounded-lg bg-base-100">
              {dgettext("moderation", "Date & Time Fields")}
            </legend>
            <DateTimeSelect.render
              :for={column <- ColumnsFilter.datetime_columns(assigns)}
              name={column.field}
              label={column.label}
              value={Ecto.Changeset.get_field(@changeset, column.field)}
              redact={@model.__schema__(:redact_fields) |> Enum.member?(column.field)}
            />
          </fieldset>
          <fieldset class="border border-base-300 bg-base-200 rounded-xl p-2">
            <legend class="px-4 border border-base-300 rounded-lg bg-base-100">
              {dgettext("moderation", "Boolean Fields")}
            </legend>
            <CheckBoxField.render
              :for={column <- ColumnsFilter.boolean_columns(assigns)}
              name={column.field}
              label={column.label}
              value={Ecto.Changeset.get_field(@changeset, column.field)}
              redact={@model.__schema__(:redact_fields) |> Enum.member?(column.field)}
            />
          </fieldset>
        </div>

        <div class="mt-4 flex flex-col space-y-4 xl:space-y-0 xl:flex-row xl:space-x-4 w-full">
          <fieldset class="flex-1 border border-base-300 bg-base-200 rounded-xl p-2">
            <legend class="px-4 border border-base-300 rounded-lg bg-base-100">
              {dgettext("moderation", "String Fields")}
            </legend>
            <TextField.render
              :for={column <- ColumnsFilter.string_columns(assigns)}
              name={column.field}
              label={column.label}
              value={Ecto.Changeset.get_field(@changeset, column.field)}
              redact={@model.__schema__(:redact_fields) |> Enum.member?(column.field)}
            />
          </fieldset>
          <fieldset class="flex-1 flex flex-col border border-base-300 bg-base-200 rounded-xl p-2">
            <legend class="px-4 border border-base-300 rounded-lg bg-base-100">
              {dgettext("moderation", "Text Fields")}
            </legend>
            <TextAreaField.render
              :for={column <- ColumnsFilter.text_columns(assigns)}
              name={column.field}
              label={column.label}
              value={Ecto.Changeset.get_field(@changeset, column.field)}
              redact={@model.__schema__(:redact_fields) |> Enum.member?(column.field)}
            />
          </fieldset>
        </div>

        <.button type="submit" class="btn btn-primary mt-4">{dgettext("moderation", "Save")}</.button>
      </.form>
    </div>
    """
  end
end
