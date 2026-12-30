defmodule PanWeb.Api.GigController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs
  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]
  alias OpenApiSpex.Schema
  alias PanWeb.{Api.Helpers, Api.Schemas, Episode, Gig, Persona}

  tags ["gigs"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getGig",
    summary: "A gig: a persona's part in an episode",
    description: "Includes the episode and the persona.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The gig", Schemas.GigDocument),
      not_found: Schemas.not_found("No such gig")
    ]

  def show(conn, %{"id" => id}, _user) do
    gig =
      Repo.get(Gig, id)
      |> Repo.preload([:persona, :episode])

    if gig do
      render(conn, "show.json-api",
        data: gig,
        opts: [include: "episode,persona"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :toggle,
    operation_id: "toggleGig",
    summary: "Proclaim a gig or take it back",
    description:
      "Adds the persona to the contributors of the episode. If it already is one, all of " <>
        "its gigs in the episode are deleted, the response has one of them. `created` and " <>
        "`deleted` say what happened. Only possible for your own personas.",
    security: Schemas.token(),
    request_body:
      Schemas.body("Episode and persona", %{
        episode_id: %Schema{type: :integer, example: 1},
        persona_id: %Schema{type: :integer, example: 1}
      }),
    responses: [
      ok: Schemas.response("The gig, created or deleted", Schemas.GigDocument),
      unauthorized: Schemas.unauthorized("the persona isn't yours"),
      not_found: Schemas.not_found("No such episode or persona")
    ]

  def toggle(conn, %{"episode_id" => episode_id, "persona_id" => persona_id}, user) do
    # the ids can be strings or, sent as JSON, numbers
    with %Episode{id: episode_id} <- Repo.get(Episode, episode_id),
         %Persona{id: persona_id} <- Repo.get(Persona, persona_id) do
      case Gig.proclaim(episode_id, persona_id, user.id) do
        {:ok, gig} ->
          gig =
            gig
            |> Repo.preload([:episode, :persona])
            |> mark_if_deleted()

          render(conn, "show.json-api",
            data: gig,
            opts: [include: "episode,persona"]
          )

        {:error, "not your persona"} ->
          Helpers.send_401(conn, "not your persona")
      end
    else
      nil -> Helpers.send_404(conn)
    end
  end
end
