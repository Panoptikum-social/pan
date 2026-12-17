defmodule PanWeb.Live.Curation.CommunityLiveTest do
  use PanWeb.ConnCase

  import Ecto.Query
  import Phoenix.LiveViewTest

  alias Pan.Repo

  alias PanWeb.{
    Category,
    CategoryPodcast,
    Community,
    Curation,
    Journal,
    Moderation,
    Podcast,
    User
  }

  setup %{conn: conn} do
    n = System.unique_integer([:positive])

    moderator =
      Repo.insert!(%User{
        name: "Moderator",
        username: "curation_#{n}",
        email: "curation_#{n}@example.com",
        moderator: true
      })

    category = Repo.insert!(%Category{title: "Curation category #{n}"})

    community =
      Repo.insert!(%Community{
        title: "Curation community #{n}",
        slug: "curation-community-#{n}",
        category_id: category.id
      })

    Repo.insert!(%Moderation{user_id: moderator.id, community_id: community.id})
    podcast = Repo.insert!(%Podcast{title: "Curation podcast #{n}", description: "d"})
    Repo.insert!(%CategoryPodcast{category_id: category.id, podcast_id: podcast.id})

    %{
      conn: init_test_session(conn, %{"user_id" => moderator.id}),
      moderator: moderator,
      category: category,
      community: community,
      podcast: podcast
    }
  end

  defp open?(category, podcast) do
    Repo.get_by!(CategoryPodcast, category_id: category.id, podcast_id: podcast.id).open_for_curation
  end

  test "mark done asks first, reopen doesn't; both are journaled", %{
    conn: conn,
    moderator: moderator,
    category: category,
    community: community,
    podcast: podcast
  } do
    {:ok, view, _html} = live(conn, "/curator/communities/#{community.slug}")

    button = element(view, "button[phx-value-podcast_id='#{podcast.id}']")
    assert render(button) =~ "data-confirm=\"Mark this podcast as done?"

    render_click(button)
    refute open?(category, podcast)
    refute has_element?(button)

    view |> element("#curation-filter") |> render_change(%{"filter" => "all", "search" => ""})
    refute render(button) =~ "data-confirm"

    render_click(button)
    assert open?(category, podcast)

    texts =
      from(j in Journal, where: j.module == "PanWeb.Curation", order_by: j.id, select: j.text)
      |> Repo.all()
      |> Enum.filter(&(&1 =~ "podcast #{podcast.id} in community #{community.id}"))

    assert texts == [
             "podcast #{podcast.id} in community #{community.id} marked done by user #{moderator.id}",
             "podcast #{podcast.id} in community #{community.id} reopened by user #{moderator.id}"
           ]
  end

  defp curate(community, podcast, grades) do
    for grade <- grades do
      n = System.unique_integer([:positive])

      curator =
        Repo.insert!(%User{
          name: "Curator",
          username: "curator_#{n}",
          email: "curator_#{n}@example.com",
          curator: true
        })

      Repo.insert!(%Curation{
        user_id: curator.id,
        podcast_id: podcast.id,
        community_id: community.id,
        grade: grade
      })
    end
  end

  test "removal score: (rather) declined +1, (rather) recommended -1, threshold 2" do
    assert Curation.removal_suggested?(%{"declined" => 1, "rather_declined" => 1})
    assert Curation.removal_suggested?(%{"declined" => 3, "recommended" => 1, "indifferent" => 4})
    refute Curation.removal_suggested?(%{"declined" => 2, "rather_recommended" => 1})
    refute Curation.removal_suggested?(%{"rather_declined" => 1, "indifferent" => 5})
    refute Curation.removal_suggested?(%{"declined" => 1, "in_progress" => 3})
    refute Curation.removal_suggested?(%{})
  end

  test "remove button only from the threshold on, asks first, keeps the curations, journaled", %{
    conn: conn,
    moderator: moderator,
    category: category,
    community: community,
    podcast: podcast
  } do
    curate(community, podcast, [:declined, :recommended])
    {:ok, view, _html} = live(conn, "/curator/communities/#{community.slug}")
    remove = element(view, "button[phx-click='remove'][phx-value-podcast_id='#{podcast.id}']")
    refute has_element?(remove)

    curate(community, podcast, [:rather_declined, :declined])
    {:ok, view, _html} = live(conn, "/curator/communities/#{community.slug}")
    remove = element(view, "button[phx-click='remove'][phx-value-podcast_id='#{podcast.id}']")
    assert render(remove) =~ "data-confirm=\"Are you sure?"

    assert render_click(remove) =~ "Podcast removed from the community."
    refute Repo.get_by(CategoryPodcast, category_id: category.id, podcast_id: podcast.id)
    refute has_element?(remove)

    assert Repo.aggregate(
             from(c in Curation, where: c.podcast_id == ^podcast.id),
             :count
           ) == 4

    assert Repo.exists?(
             from(j in Journal,
               where:
                 j.module == "PanWeb.Curation" and j.method == "remove" and
                   j.text ==
                     ^"podcast #{podcast.id} removed from community #{community.id} by user #{moderator.id}"
             )
           )
  end

  test "renders in German for a user with locale de", %{
    conn: conn,
    moderator: moderator,
    community: community,
    podcast: podcast
  } do
    moderator |> User.locale_changeset(%{locale: "de"}) |> Repo.update!()

    {:ok, view, html} = live(conn, "/curator/communities/#{community.slug}")

    assert html =~ "Kuratierungen in #{community.title}"

    button = element(view, "button[phx-value-podcast_id='#{podcast.id}']")
    assert render(button) =~ "offen – als erledigt markieren"
    assert render(button) =~ "data-confirm=\"Diesen Podcast als erledigt markieren?"
  end
end
