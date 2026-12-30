defmodule PanWeb.Api.DelegationController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema
  alias PanWeb.{Api.Helpers, Api.Schemas, Delegation, Manifestation, Persona}
  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]

  tags ["delegations"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getDelegation",
    summary: "A delegation: a persona that stands for another one",
    description:
      "Includes both personas: the gigs and engagements of `persona` are also shown with " <>
        "`delegate`. Only possible if both personas are yours.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The delegation", Schemas.DelegationDocument),
      unauthorized: Schemas.unauthorized("one of the personas isn't yours"),
      not_found: Schemas.not_found("No such delegation")
    ]

  def show(conn, %{"id" => id}, user) do
    persona_ids =
      from(m in Manifestation,
        where: m.user_id == ^user.id,
        select: m.persona_id
      )
      |> Repo.all()

    delegation =
      Repo.get(Delegation, id)
      |> Repo.preload([:persona, :delegate])

    if delegation do
      if delegation.persona_id in persona_ids and delegation.delegate_id in persona_ids do
        render(conn, "show.json-api",
          data: delegation,
          opts: [include: "persona,delegate"]
        )
      else
        Helpers.send_401(conn, "You are not a manifestation of both of this personas.")
      end
    else
      Helpers.send_404(conn)
    end
  end

  operation :toggle,
    operation_id: "toggleDelegation",
    summary: "Create a delegation or delete it",
    description:
      "Creates the delegation, or deletes it if there is one already. `created` and `deleted` " <>
        "say what happened. Only possible if both personas are yours.",
    security: Schemas.token(),
    request_body:
      Schemas.form("The two personas", %{
        persona_id: %Schema{type: :integer, example: 1},
        delegate_id: %Schema{
          type: :integer,
          example: 2,
          description: "The persona that shows the gigs and engagements of the other one, too"
        }
      }),
    responses: [
      ok: Schemas.response("The delegation, created or deleted", Schemas.DelegationDocument),
      unauthorized: Schemas.unauthorized("one of the personas isn't yours"),
      not_found: Schemas.not_found("No such persona"),
      precondition_failed: Schemas.response("Both personas are the same", Schemas.ErrorDocument)
    ]

  def toggle(conn, %{"persona_id" => id, "delegate_id" => delegate_id}, user) do
    id = String.to_integer(id)
    delegate_id = String.to_integer(delegate_id)

    with %PanWeb.Persona{} <- Repo.get(Persona, id),
         %PanWeb.Persona{} <- Repo.get(Persona, delegate_id),
         true <- delegate_id != id do
      persona_ids =
        from(m in Manifestation,
          where: m.user_id == ^user.id,
          select: m.persona_id
        )
        |> Repo.all()

      if id in persona_ids and delegate_id in persona_ids do
        toggle_delegation(conn, id, delegate_id)
      else
        Helpers.send_401(conn, "You are not a manifestation of both of this personas.")
      end
    else
      nil ->
        Helpers.send_404(conn)

      false ->
        Helpers.send_error(
          conn,
          412,
          "Precondition Failed",
          "delegations can only happen between different personas"
        )
    end
  end

  defp toggle_delegation(conn, id, delegate_id) do
    case Repo.get_by(Delegation, persona_id: id, delegate_id: delegate_id) do
      nil ->
        {:ok, delegation} =
          %Delegation{persona_id: id, delegate_id: delegate_id}
          |> Repo.insert()

        delegation =
          delegation
          |> Repo.preload([:persona, :delegate])
          |> mark_if_deleted()

        render(conn, "show.json-api",
          data: delegation,
          opts: [include: "persona,delegate"]
        )

      delegation ->
        delegation =
          Repo.delete!(delegation)
          |> Repo.preload([:persona, :delegate])
          |> mark_if_deleted()

        render(conn, "show.json-api",
          data: delegation,
          opts: [include: "persona,delegate"]
        )
    end
  end
end
