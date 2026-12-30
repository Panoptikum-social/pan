defmodule PanWeb.Live.FormRecoveryTest do
  @moduledoc """
  LiveView restores the input of a form after a reconnect only if the form has
  an id of its own (#822).
  """
  use PanWeb.ConnCase

  import Phoenix.LiveViewTest

  alias Pan.Repo
  alias PanWeb.{Category, CategoryPodcast, Community, Manifestation, Moderation}
  alias PanWeb.{Persona, Podcast, User}

  setup %{conn: conn} do
    n = System.unique_integer([:positive])

    user =
      Repo.insert!(%User{
        name: "Test",
        username: "forms_#{n}",
        email: "forms_#{n}@example.com",
        admin: true,
        moderator: true
      })

    category = Repo.insert!(%Category{title: "Forms #{n}"})

    community =
      Repo.insert!(%Community{title: "Forms #{n}", slug: "forms-#{n}", category_id: category.id})

    Repo.insert!(%Moderation{user_id: user.id, community_id: community.id})
    podcast = Repo.insert!(%Podcast{title: "Forms #{n}", description: "d"})
    Repo.insert!(%CategoryPodcast{category_id: category.id, podcast_id: podcast.id})
    persona = Repo.insert!(%Persona{pid: "forms-#{n}", name: "Forms"})
    Repo.insert!(%Manifestation{user_id: user.id, persona_id: persona.id})

    %{
      conn: init_test_session(conn, %{"user_id" => user.id}),
      community: community,
      persona: persona,
      podcast: podcast
    }
  end

  test "every form with phx-change has its own id", context do
    %{conn: conn, community: community, persona: persona, podcast: podcast} = context

    for {path, form_id} <- [
          {"/pan/personas/#{persona.id}/edit", "persona-form"},
          {"/moderator/moderation/#{community.slug}", "search-existing-podcast-form"},
          {"/moderator/moderation/#{community.slug}/podcast/#{podcast.id}",
           "record_form_podcast_#{podcast.id}-form"},
          {"/admin/databrowser/podcast", "index_table-search-mode"},
          {"/admin/databrowser/podcast/#{podcast.id}/edit",
           "record_form_podcast_#{podcast.id}-form"}
        ] do
      {:ok, _view, html} = live(conn, path)
      ids = html |> Floki.parse_document!() |> Floki.find("form[phx-change]") |> Enum.map(&id/1)

      assert form_id in ids, "#{path}: #{inspect(ids)}"
      assert nil not in ids, path
      assert ids == Enum.uniq(ids), path
    end
  end

  defp id(form), do: form |> Floki.attribute("id") |> List.first()
end
