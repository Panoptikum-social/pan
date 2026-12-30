defmodule PanWeb.Api.PersonaControllerTest do
  @moduledoc """
  Responses of the endpoints for personas and their gigs, engagements and
  delegations against the OpenAPI spec. `searchPersonas` needs Manticore and
  isn't tested.
  """
  use PanWeb.ConnCase

  import OpenApiSpex.TestAssertions
  import Pan.Parser.MyDateTime, only: [now: 0]
  import PanWeb.ApiSpecHelpers

  alias Pan.Repo

  alias PanWeb.{
    Delegation,
    Engagement,
    Episode,
    Gig,
    Manifestation,
    Persona,
    Podcast,
    User
  }

  setup %{conn: conn} do
    unique = System.unique_integer([:positive])

    user =
      Repo.insert!(%User{
        name: "Test User",
        username: "user_#{unique}",
        email: "user_#{unique}@example.com",
        email_verified: true
      })

    [persona, delegate, foreign] =
      for name <- ~w(persona delegate foreign) do
        Repo.insert!(%Persona{pid: "#{name}-#{unique}", name: name})
      end

    for mine <- [persona, delegate],
        do: Repo.insert!(%Manifestation{user_id: user.id, persona_id: mine.id})

    podcast =
      Repo.insert!(%Podcast{title: "Podcast #{unique}", update_intervall: 24, next_update: now()})

    episode = Repo.insert!(%Episode{podcast_id: podcast.id, title: "Episode"})

    %{
      conn: with_token(conn, user),
      persona: persona,
      delegate: delegate,
      foreign: foreign,
      podcast: podcast,
      episode: episode
    }
  end

  defp insert_gig(%{persona: persona, episode: episode}, role \\ "host"),
    do:
      Repo.insert!(%Gig{
        persona_id: persona.id,
        episode_id: episode.id,
        role: role,
        publishing_date: now()
      })

  defp insert_engagement(%{persona: persona, podcast: podcast}, role \\ "host"),
    do:
      Repo.insert!(%Engagement{
        persona_id: persona.id,
        podcast_id: podcast.id,
        role: role,
        from: ~D[2020-01-01]
      })

  defp insert_delegation(%{persona: persona, delegate: delegate}),
    do: Repo.insert!(%Delegation{persona_id: persona.id, delegate_id: delegate.id})

  defp redirect_to(persona, target),
    do: persona |> Ecto.Changeset.change(redirect_id: target.id) |> Repo.update!()

  # checks status and spec, returns the decoded response
  defp assert_response(conn, status, operation_id) do
    response = json_response(conn, status)
    assert_operation_response(conn, operation_id)
    response
  end

  test "listPersonas", %{conn: conn} = context do
    redirect_to(context.persona, context.foreign)

    # one per page: included has only the redirect targets that aren't in data
    responses =
      for page <- 1..Repo.aggregate(Persona, :count) do
        conn
        |> get_with_spec("/jsonapi/personas?page[size]=1&page[number]=#{page}")
        |> assert_response(200, "listPersonas")
      end

    id = to_string(context.persona.id)
    assert response = Enum.find(responses, &(hd(&1["data"])["id"] == id))
    assert included_types(response) == ~w(persona)
    assert response["links"]["self"] =~ "/jsonapi/personas?"
  end

  test "getPersona counts delegated gigs and lists nothing twice (#802, #803)", context do
    insert_delegation(context)
    for role <- ~w(host guest editor), do: insert_gig(context, role)
    for role <- ~w(host editor), do: insert_engagement(context, role)

    response =
      context.conn
      |> get_with_spec("/jsonapi/personas/#{context.delegate.id}?page[size]=2")
      |> assert_response(200, "getPersona")

    assert response["links"]["last"] =~ "page[number]=2"

    assert %{
             "gigs" => %{"data" => [_, _]},
             "episodes" => %{"data" => [_]},
             "engagements" => %{"data" => [_, _]},
             "podcasts" => %{"data" => [_]}
           } = response["data"]["relationships"]
  end

  test "IDs can be JSON numbers (#805)", %{conn: conn} = context do
    persona_id = context.persona.id

    for {path, operation_id, params} <- [
          {"gigs/toggle", "toggleGig", %{persona_id: persona_id, episode_id: context.episode.id}},
          {"delegations/toggle", "toggleDelegation",
           %{persona_id: persona_id, delegate_id: context.delegate.id}},
          {"personas/#{persona_id}/redirect", "redirectPersona",
           %{target_id: context.delegate.id}}
        ] do
      conn
      |> put_req_header("content-type", "application/json")
      |> post_with_spec("/jsonapi/pan/#{path}", Jason.encode!(params))
      |> assert_response(200, operation_id)
    end
  end

  test "getPersona", %{conn: conn} = context do
    insert_gig(context)
    insert_engagement(context)
    insert_delegation(context)
    redirect_to(context.persona, context.foreign)

    response =
      conn
      |> get_with_spec("/jsonapi/personas/#{context.persona.id}")
      |> assert_response(200, "getPersona")

    assert included_types(response) == ~w(engagement episode gig persona podcast)

    # the delegate has the gigs and engagements, too
    response =
      conn
      |> get_with_spec("/jsonapi/personas/#{context.delegate.id}")
      |> assert_response(200, "getPersona")

    assert included_types(response) == ~w(engagement episode gig podcast)
  end

  test "getGig and getEngagement", %{conn: conn} = context do
    gig = insert_gig(context)
    engagement = insert_engagement(context)

    response = conn |> get_with_spec("/jsonapi/gigs/#{gig.id}") |> assert_response(200, "getGig")
    assert included_types(response) == ~w(episode persona)

    response =
      conn
      |> get_with_spec("/jsonapi/engagements/#{engagement.id}")
      |> assert_response(200, "getEngagement")

    assert included_types(response) == ~w(persona podcast)
  end

  test "toggleGig creates and deletes the gig", %{conn: conn} = context do
    params = %{"episode_id" => "#{context.episode.id}", "persona_id" => "#{context.persona.id}"}

    for {created, deleted, count} <- [{true, false, 1}, {false, true, 0}] do
      response =
        conn
        |> post_with_spec("/jsonapi/pan/gigs/toggle", params)
        |> assert_response(200, "toggleGig")

      assert %{"created" => ^created, "deleted" => ^deleted} = response["data"]["attributes"]
      assert included_types(response) == ~w(episode persona)
      assert Repo.aggregate(Ecto.assoc(context.persona, :gigs), :count) == count
    end

    for {params, status} <- [
          {%{params | "persona_id" => "#{context.foreign.id}"}, 401},
          {%{params | "episode_id" => "999999999"}, 404}
        ] do
      conn
      |> post_with_spec("/jsonapi/pan/gigs/toggle", params)
      |> assert_response(status, "toggleGig")
    end
  end

  test "toggleGig takes back all roles at once (#807)", %{conn: conn} = context do
    for role <- ~w(host editor), do: insert_gig(context, role)
    assert Gig.exists?(context.persona.id, context.episode.id)

    params = %{"episode_id" => "#{context.episode.id}", "persona_id" => "#{context.persona.id}"}

    response =
      conn
      |> post_with_spec("/jsonapi/pan/gigs/toggle", params)
      |> assert_response(200, "toggleGig")

    assert %{"created" => false, "deleted" => true} = response["data"]["attributes"]
    refute Gig.exists?(context.persona.id, context.episode.id)
  end

  test "toggleDelegation and getDelegation", %{conn: conn} = context do
    params = %{
      "persona_id" => "#{context.persona.id}",
      "delegate_id" => "#{context.delegate.id}"
    }

    toggle = &post_with_spec(conn, "/jsonapi/pan/delegations/toggle", &1)
    response = params |> toggle.() |> assert_response(200, "toggleDelegation")
    assert %{"created" => true, "deleted" => false} = response["data"]["attributes"]

    path = "/jsonapi/pan/delegations/#{response["data"]["id"]}"
    response = conn |> get_with_spec(path) |> assert_response(200, "getDelegation")
    assert included_types(response) == ~w(persona)

    response = params |> toggle.() |> assert_response(200, "toggleDelegation")
    assert %{"created" => false, "deleted" => true} = response["data"]["attributes"]
    conn |> get_with_spec(path) |> assert_response(404, "getDelegation")

    for {delegate_id, status} <- [
          {context.foreign.id, 401},
          {999_999_999, 404},
          {context.persona.id, 412}
        ] do
      %{params | "delegate_id" => "#{delegate_id}"}
      |> toggle.()
      |> assert_response(status, "toggleDelegation")
    end
  end

  test "updatePersona", %{conn: conn} = context do
    path = "/jsonapi/pan/personas/#{context.persona.id}"

    response =
      conn
      |> patch_with_spec(path, %{"name" => "New name", "fediverse_address" => "@a@example.com"})
      |> assert_response(200, "updatePersona")

    assert response["data"]["attributes"]["name"] == "New name"
    assert Repo.reload!(context.persona).fediverse_address == "@a@example.com"

    conn |> patch_with_spec(path, %{"name" => ""}) |> assert_response(422, "updatePersona")

    # one grapheme each, but two codepoints
    for name <- [String.duplicate("x", 256), String.duplicate("e\u0301", 128)] do
      conn |> patch_with_spec(path, %{"name" => name}) |> assert_response(422, "updatePersona")
    end

    conn
    |> patch_with_spec("/jsonapi/pan/personas/#{context.foreign.id}", %{"name" => "Mine"})
    |> assert_response(401, "updatePersona")
  end

  describe "email addresses (#804)" do
    setup %{persona: persona, foreign: foreign} do
      for own_or_not <- [persona, foreign],
          do: own_or_not |> Ecto.Changeset.change(email: "secret@example.com") |> Repo.update!()

      :ok
    end

    defp email(conn, persona) do
      conn
      |> get_with_spec("/jsonapi/personas/#{persona.id}")
      |> assert_response(200, "getPersona")
      |> get_in(["data", "attributes", "email"])
    end

    test "only the owner sees the address of a persona", %{conn: conn} = context do
      assert email(conn, context.persona) == "secret@example.com"
      assert email(conn, context.foreign) == "redacted"
      assert email(build_conn(), context.persona) == "redacted"
      assert email(build_conn(), context.delegate) == nil
    end

    test "included personas are redacted, too", %{conn: conn} = context do
      gig = insert_gig(context)
      insert_engagement(context)

      for path <- [
            "gigs/#{gig.id}",
            "episodes/#{context.episode.id}",
            "podcasts/#{context.podcast.id}"
          ] do
        body = build_conn() |> get_with_spec("/jsonapi/#{path}") |> response(200)
        assert body =~ ~s("email":"redacted")
        refute body =~ "secret@example.com"
      end

      assert conn |> get_with_spec("/jsonapi/pan/users/my") |> response(200) =~
               "secret@example.com"
    end

    test "sending the redacted value back keeps the address", %{conn: conn, persona: persona} do
      path = "/jsonapi/pan/personas/#{persona.id}"

      conn
      |> patch_with_spec(path, %{"email" => "redacted", "name" => "New"})
      |> assert_response(200, "updatePersona")

      assert %{email: "secret@example.com", name: "New"} = Repo.reload!(persona)
    end
  end

  test "redirectPersona and cancelPersonaRedirect", %{conn: conn} = context do
    path = "/jsonapi/pan/personas/#{context.persona.id}"
    redirect = &post_with_spec(conn, "#{path}/redirect", %{"target_id" => "#{&1}"})

    response = context.delegate.id |> redirect.() |> assert_response(200, "redirectPersona")

    assert response["data"]["relationships"]["redirect"]["data"]["id"] ==
             to_string(context.delegate.id)

    for {target_id, status} <- [
          {context.foreign.id, 401},
          {999_999_999, 404},
          {context.persona.id, 412}
        ] do
      target_id |> redirect.() |> assert_response(status, "redirectPersona")
    end

    conn
    |> post_with_spec("#{path}/cancel_redirect")
    |> assert_response(200, "cancelPersonaRedirect")

    assert Repo.reload!(context.persona).redirect_id == nil

    conn
    |> post_with_spec("/jsonapi/pan/personas/#{context.foreign.id}/cancel_redirect")
    |> assert_response(401, "cancelPersonaRedirect")
  end

  test "claimPersona", %{conn: conn, foreign: foreign} do
    path = "/jsonapi/pan/personas/#{foreign.id}/claim"
    response = conn |> post_with_spec(path) |> assert_response(401, "claimPersona")
    assert hd(response["errors"])["detail"] =~ "no email address"

    foreign |> Ecto.Changeset.change(email: "persona@example.com") |> Repo.update!()
    conn |> post_with_spec(path) |> assert_response(200, "claimPersona")

    conn
    |> post_with_spec("/jsonapi/pan/personas/999999999/claim")
    |> assert_response(404, "claimPersona")
  end

  test "errors without a token and for unknown IDs", context do
    for {path, operation_id} <- [
          {"pan/gigs/toggle", "toggleGig"},
          {"pan/delegations/toggle", "toggleDelegation"},
          {"pan/personas/1/redirect", "redirectPersona"},
          {"pan/personas/1/cancel_redirect", "cancelPersonaRedirect"},
          {"pan/personas/1/claim", "claimPersona"}
        ] do
      build_conn() |> post_with_spec("/jsonapi/#{path}") |> assert_response(401, operation_id)
    end

    for {path, operation_id} <- [
          {"personas", "getPersona"},
          {"gigs", "getGig"},
          {"engagements", "getEngagement"}
        ] do
      context.conn
      |> get_with_spec("/jsonapi/#{path}/999999999")
      |> assert_response(404, operation_id)
    end
  end
end
