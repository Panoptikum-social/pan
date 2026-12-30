defmodule PanWeb.Live.Persona.Edit do
  use PanWeb, :live_view
  on_mount PanWeb.Live.Auth
  import PanWeb.CoreComponents

  alias PanWeb.{Manifestation, Persona, Endpoint, User, Image}
  alias PanWeb.Component.OvertypeField
  import PanWeb.Router.Helpers

  def mount(%{"id" => id}, _session, %{assigns: assigns} = socket) do
    manifestation = Manifestation.get_with_persona(assigns.current_user_id, id)

    case manifestation do
      nil ->
        {:ok, assign(socket, not_allowed: true)}

      manifestation ->
        {:ok,
         assign(socket,
           not_allowed: false,
           persona: manifestation.persona,
           current_user: User.get_by_id(assigns.current_user_id),
           changeset: Persona.changeset(manifestation.persona) |> Map.put(:action, :insert),
           page_title:
             dgettext("frontend", "Edit Persona %{name}", name: manifestation.persona.name)
         )}
    end
  end

  def handle_event("validate", %{"persona" => persona_params}, %{assigns: assigns} = socket) do
    changeset =
      Persona.user_changeset(assigns.persona, persona_params) |> Map.put(:action, :insert)

    {:noreply, assign(socket, changeset: changeset)}
  end

  def handle_event("save", %{"persona" => persona_params}, %{assigns: assigns} = socket) do
    thumbnail = Image.get_by_persona_id(assigns.persona.id)
    if thumbnail, do: Image.delete_asset(thumbnail)
    Image.download_thumbnail("persona", assigns.persona.id, persona_params["image_url"])

    changeset = Persona.user_changeset(assigns.persona, persona_params)

    case Pan.Repo.update(changeset) do
      {:ok, _persona} ->
        Pan.Search.Persona.update_index(assigns.persona.id, changeset.changes)

        {:noreply,
         socket
         |> put_flash(:info, dgettext("frontend", "Persona updated successfully."))
         |> push_navigate(to: user_frontend_path(Endpoint, :my_profile))}

      {:error, changeset} ->
        {:noreply, assign(socket, changeset: changeset)}
    end
  end

  def render(%{not_allowed: true} = assigns) do
    ~H"""
    <div class="m-4">
      {dgettext("frontend", "You are not allowed to change this persona.")}
    </div>
    """
  end

  def render(assigns) do
    ~H"""
    <div class="m-4">
      <h1 class="text-3xl">{dgettext("frontend", "Edit persona")}</h1>

      <.form
        :let={f}
        for={@changeset}
        id="persona-form"
        class="p-4 mb-4 flex flex-col items-start space-y-4"
        phx-change="validate"
        phx-submit="save"
      >
        <.error :if={!@changeset.valid?}>
          {dgettext("frontend", "This persona is not valid. Please check the errors below!")}
        </.error>

        <.input
          field={f[:pid]}
          class="input"
          label={dgettext("frontend", "PanoptikumID")}
        />

        <.input
          field={f[:name]}
          label={dgettext("frontend", "Name")}
          class="w-full input"
        />

        <.input
          field={f[:uri]}
          label={dgettext("frontend", "Uri")}
          class="w-full input"
        />

        <.input
          type="email"
          field={f[:email]}
          label={dgettext("frontend", "Email")}
          class="w-full input"
        />

        <.input
          field={f[:fediverse_address]}
          label={dgettext("frontend", "Fediverse Address")}
          placeholder="@username@domain.social"
          class="w-full input"
        />
        <p class="text-base-content/70">
          {dgettext("frontend", "(support is experimental and data might not be imported currently)")}
        </p>

        <.input
          field={f[:image_url]}
          label={dgettext("frontend", "Image URL")}
          class="input w-full"
        />

        <.input
          field={f[:image_title]}
          class="input w-full"
          label={dgettext("frontend", "Image title")}
        />

        <.input
          field={f[:description]}
          class="input w-full"
          label={dgettext("frontend", "Description")}
        />

        <OvertypeField.render
          field={f[:long_description]}
          label={dgettext("frontend", "Long description")}
        />

        <.button type="submit" class="btn btn-info">{dgettext("frontend", "Submit")}</.button>
      </.form>

      <a
        href={user_frontend_path(Endpoint, :my_profile)}
        class="underline hover:text-primary"
      >{dgettext("frontend", "Back")}</a>
    </div>
    """
  end
end
