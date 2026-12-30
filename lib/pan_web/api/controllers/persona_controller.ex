defmodule PanWeb.Api.PersonaController do
  use PanWeb, :controller

  alias PanWeb.{
    Api.Helpers,
    Api.ErrorView,
    Api.Schemas,
    Delegation,
    Engagement,
    Episode,
    Gig,
    Manifestation,
    Persona,
    Podcast
  }

  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  alias OpenApiSpex.Schema

  tags ["personas"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :index,
    operation_id: "listPersonas",
    summary: "All personas by name",
    description: "Includes the personas they redirect to.",
    parameters: [page: Schemas.page_parameter()],
    responses: [
      ok: Schemas.response("Personas", Schemas.PersonaListDocument)
    ]

  def index(conn, params, _user) do
    page =
      if is_map(params["page"]) do
        get_in(params, ["page", "number"]) || "1"
      else
        "1"
      end
      |> String.to_integer()

    size =
      if is_map(params["page"]) do
        get_in(params, ["page", "size"]) || "10"
      else
        "10"
      end
      |> String.to_integer()
      |> min(1000)

    offset = (page - 1) * size

    total = Repo.aggregate(Persona, :count, :id)
    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_persona_url(:index)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    personas =
      from(p in Persona,
        order_by: :name,
        limit: ^size,
        offset: ^offset,
        preload: :redirect
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: personas,
      opts: [page: links, include: "redirect"]
    )
  end

  operation :show,
    operation_id: "getPersona",
    summary: "A persona with its gigs",
    description:
      "Includes the persona it redirects to, its delegates, engagements, podcasts and a page " <>
        "of its gigs and episodes, latest first. Those of the personas it is a delegate of " <>
        "are among them.",
    parameters: [
      id: Schemas.id_parameter(),
      page: Schemas.page_parameter("Pagination of the gigs and episodes")
    ],
    responses: [
      ok: Schemas.response("The persona", Schemas.PersonaDocument),
      not_found: Schemas.not_found("No such persona")
    ]

  def show(conn, %{"id" => id} = params, _user) do
    delegator_ids =
      from(d in Delegation,
        where: d.delegate_id == ^id,
        select: d.persona_id
      )
      |> Repo.all()

    persona_ids = [id | delegator_ids]

    page =
      if is_map(params["page"]) do
        get_in(params, ["page", "number"]) || "1"
      else
        "1"
      end
      |> String.to_integer()

    size =
      if is_map(params["page"]) do
        get_in(params, ["page", "size"]) || "10"
      else
        "10"
      end
      |> String.to_integer()
      |> min(1000)

    offset = (page - 1) * size

    total =
      from(g in Gig, where: g.persona_id in ^persona_ids)
      |> Repo.aggregate(:count)

    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_persona_url(:show, id)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    persona =
      Repo.get(Persona, id)
      |> Repo.preload([:redirect, :delegates, :podcasts])

    gigs =
      from(g in Gig,
        where: g.persona_id in ^persona_ids,
        order_by: [desc: g.publishing_date],
        offset: ^offset,
        limit: ^size
      )
      |> Repo.all()

    # each episode once, even if several of the gigs are in it
    episodes_by_id =
      from(e in Episode, where: e.id in ^Enum.map(gigs, & &1.episode_id))
      |> Repo.all()
      |> Map.new(&{&1.id, &1})

    episodes =
      gigs
      |> Enum.map(&episodes_by_id[&1.episode_id])
      |> Enum.reject(&is_nil/1)
      |> Enum.uniq()

    engagements =
      from(e in Engagement, where: e.persona_id in ^persona_ids)
      |> Repo.all()

    podcasts =
      from(p in Podcast, where: p.id in ^Enum.map(engagements, & &1.podcast_id))
      |> Repo.all()

    if persona do
      persona =
        struct(persona,
          gigs: gigs,
          engagements: engagements,
          podcasts: podcasts,
          episodes: episodes
        )

      render(conn, "show.json-api",
        data: persona,
        gigs: gigs,
        engagements: engagements,
        opts: [page: links, include: "redirect,delegates,engagements,gigs,podcasts,episodes"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :search,
    operation_id: "searchPersonas",
    summary: "Search personas",
    description: "Includes the personas they redirect to, their delegates and podcasts.",
    parameters: [
      filter: [
        in: :query,
        type: :string,
        required: true,
        description: "The search term",
        example: "smith"
      ],
      page: Schemas.page_parameter()
    ],
    responses: [
      ok: Schemas.response("Personas", Schemas.PersonaSearchDocument),
      not_found: Schemas.response("Nothing found", Schemas.ErrorDocument)
    ]

  def search(conn, params, _user) do
    page =
      if is_map(params["page"]) do
        get_in(params, ["page", "number"]) || "1"
      else
        "1"
      end
      |> String.to_integer()

    size =
      if is_map(params["page"]) do
        get_in(params, ["page", "size"]) || "10"
      else
        "10"
      end
      |> String.to_integer()
      |> min(1000)

    offset = (page - 1) * size

    hits =
      Pan.Search.query(index: "personas", term: params["filter"], limit: size, offset: offset)

    if hits["total"] > 0 do
      total = Enum.min([hits["total"], 10_000])
      total_pages = div(total - 1, size) + 1

      links =
        conn
        |> api_persona_url(:search)
        |> Helpers.pagination_links({page, size, total_pages}, conn)

      persona_ids = Enum.map(hits["hits"], fn hit -> hit["_id"] end)

      personas =
        from(p in Persona,
          where: p.id in ^persona_ids,
          preload: [:redirect, :delegates, :podcasts]
        )
        |> Repo.all()

      render(conn, "index.json-api",
        data: personas,
        opts: [page: links, include: "redirect,delegates,podcasts"]
      )
    else
      Helpers.send_error(
        conn,
        404,
        "Nothing found",
        "No matching personas found in the data base."
      )
    end
  end

  operation :update,
    operation_id: "updatePersona",
    summary: "Change a persona",
    description:
      "Changes only the parameters you send. Only possible for your own personas. " <>
        "`PUT` does the same as `PATCH`.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    request_body:
      {"The new values", %{"application/json" => [], "application/x-www-form-urlencoded" => []},
       Schemas.PersonaUpdate, required: true},
    responses: [
      ok: Schemas.response("The changed persona", Schemas.PersonaDocument),
      unauthorized: Schemas.unauthorized("the persona isn't yours"),
      unprocessable_entity: Schemas.response("Invalid parameters", Schemas.ErrorDocument)
    ]

  def update(conn, %{"id" => id} = params, user) do
    manifestation =
      from(m in Manifestation,
        where: m.user_id == ^user.id and m.persona_id == ^id,
        preload: :persona
      )
      |> Repo.one()

    case manifestation do
      nil ->
        Helpers.send_401(conn, "You are not a manifestation of this persona.")

      manifestation ->
        persona = manifestation.persona
        changeset = Persona.user_changeset(persona, Helpers.drop_redacted_email(params))

        case Repo.update(changeset) do
          {:ok, persona} ->
            Pan.Search.Persona.update_index(persona.id, changeset.changes)
            show(conn, %{"id" => persona.id}, user)

          {:error, changeset} ->
            conn
            |> put_status(422)
            |> render(:errors, data: changeset)
        end
    end
  end

  operation :redirect,
    operation_id: "redirectPersona",
    summary: "Redirect a persona to another one",
    description:
      "For personas that exist more than once: visitors of this persona get to the other one, " <>
        "and the search no longer finds this one. Only possible if both personas are yours.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    request_body:
      Schemas.body("The other persona", %{
        target_id: %Schema{type: :integer, example: 2, description: "ID of the other persona"}
      }),
    responses: [
      ok: Schemas.response("The redirected persona", Schemas.PersonaDocument),
      unauthorized: Schemas.unauthorized("one of the personas isn't yours"),
      not_found: Schemas.not_found("No such persona"),
      precondition_failed: Schemas.response("Both personas are the same", Schemas.ErrorDocument)
    ]

  def redirect(conn, %{"id" => id, "target_id" => target_id}, user) do
    # the ids can be strings or, sent as JSON, numbers
    with %Persona{id: id} <- Repo.get(Persona, id),
         %Persona{id: target_id} <- Repo.get(Persona, target_id),
         true <- target_id != id do
      persona_ids =
        from(m in Manifestation,
          where: m.user_id == ^user.id,
          select: m.persona_id
        )
        |> Repo.all()

      if id in persona_ids && target_id in persona_ids do
        from(p in Persona, where: p.id == ^id)
        |> Repo.update_all(set: [redirect_id: target_id])

        Pan.Search.Persona.delete_index(id)
        show(conn, %{"id" => id}, user)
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
          "redirects can only happen between different personas"
        )
    end
  end

  operation :cancel_redirect,
    operation_id: "cancelPersonaRedirect",
    summary: "Cancel the redirect of a persona",
    description: "Only possible for your own personas.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The persona", Schemas.PersonaDocument),
      unauthorized: Schemas.unauthorized("the persona isn't yours")
    ]

  def cancel_redirect(conn, %{"id" => id}, user) do
    id = String.to_integer(id)

    persona_ids =
      from(m in Manifestation,
        where: m.user_id == ^user.id,
        select: m.persona_id
      )
      |> Repo.all()

    if id in persona_ids do
      from(p in Persona, where: p.id == ^id)
      |> Repo.update_all(set: [redirect_id: nil])

      Pan.Search.Persona.update_index(id)
      show(conn, %{"id" => id}, user)
    else
      Helpers.send_401(conn, "You are not a manifestation of this persona.")
    end
  end

  operation :claim,
    operation_id: "claimPersona",
    summary: "Claim a persona",
    description:
      "Sends an email to the address of the persona, with a link that makes the persona yours. " <>
        "The email contains your name, username and email address.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok:
        Schemas.response(
          "The email has been sent. This response has the error format, too, with status 200",
          Schemas.ErrorDocument
        ),
      unauthorized: Schemas.unauthorized("the persona has no email address"),
      not_found: Schemas.not_found("No such persona")
    ]

  def claim(conn, %{"id" => id}, user) do
    case persona = Repo.get(Persona, id) do
      %PanWeb.Persona{} ->
        if persona.email do
          PanWeb.Endpoint
          |> Phoenix.Token.sign("persona", id)
          |> Pan.Email.confirm_persona_claim_link_html_email(user, persona)
          |> Pan.Mailer.deliver()

          conn
          |> put_view(ErrorView)
          |> put_status(200)
          |> render(:errors,
            data: %{
              code: 200,
              status: 200,
              title: "OK",
              detail: "An Email to the Persona has been sent"
            }
          )
        else
          Helpers.send_401(conn, "The persona has no email address the claim could be sent to.")
        end

      nil ->
        Helpers.send_404(conn)
    end
  end
end
