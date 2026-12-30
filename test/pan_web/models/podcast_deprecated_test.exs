defmodule PanWeb.PodcastDeprecatedTest do
  use Pan.DataCase

  import Pan.Parser.MyDateTime, only: [now: 0]

  alias Pan.Repo
  alias PanWeb.{Enclosure, Episode, Feed, Podcast}

  defp insert_retired_podcast(url) do
    podcast =
      Repo.insert!(%Podcast{title: "Retired", retired: true, update_intervall: 24})

    episode = Repo.insert!(%Episode{podcast_id: podcast.id, title: "One", publishing_date: now()})
    Repo.insert!(%Enclosure{episode_id: episode.id, url: url <> "/1.mp3"})
    Repo.insert!(%Feed{podcast_id: podcast.id, self_link_url: url <> "/feed"})
    podcast
  end

  defp probe(podcast), do: Podcast.get_deprecated(10) |> Enum.find(&(&1.id == podcast.id))

  describe "get_deprecated/1" do
    test "names the reason when a host is blocked, instead of CaseClauseError (#793)" do
      probed = "http://127.0.0.1" |> insert_retired_podcast() |> probe()

      assert probed.feed_status_code == :blocked_host
      assert probed.episode_status_code == :blocked_host
      assert probed.recommended_action == :inconclusive
    end

    test "shows status codes, also behind redirects, and recommends by them" do
      Application.put_env(:pan, :ssrf_guard_allowed_hosts, ["localhost"])
      on_exit(fn -> Application.delete_env(:pan, :ssrf_guard_allowed_hosts) end)
      {:ok, _} = TestServer.HTTP.start()
      moved = TestServer.HTTP.url("/moved.mp3")

      TestServer.HTTP.handle("/feed", method: :get, to: &Plug.Conn.resp(&1, 404, ""))

      TestServer.HTTP.handle("/1.mp3",
        method: :head,
        to: &(&1 |> Plug.Conn.put_resp_header("location", moved) |> Plug.Conn.resp(302, ""))
      )

      TestServer.HTTP.handle("/moved.mp3", method: :head, to: &Plug.Conn.resp(&1, 410, ""))

      probed = TestServer.HTTP.url() |> insert_retired_podcast() |> probe()

      assert probed.feed_status_code == 404
      assert probed.episode_status_code == 410
      assert probed.recommended_action == :delete
    end
  end
end
