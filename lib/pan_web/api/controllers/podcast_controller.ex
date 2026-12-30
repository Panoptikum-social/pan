defmodule PanWeb.Api.PodcastController do
  use PanWeb, :controller
  use JaSerializer
  use OpenApiSpex.ControllerSpecs

  alias PanWeb.{
    Api.Helpers,
    Api.Schemas,
    ApiRequestError,
    Episode,
    FormerPodcast,
    Like,
    Podcast,
    Subscription,
    User
  }

  import PanWeb.Api.Helpers, only: [send_504: 2, add_etag_header: 2]

  import Pan.Parser.MyDateTime,
    only: [now: 0, time_shift: 2, time_diff: 3, in_the_past?: 1]

  tags ["podcasts"]

  # the two endpoints wisspod.de polls, for the moderators' API error page
  plug(:record_errors when action in [:show, :trigger_episode_update])

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :index,
    operation_id: "listPodcasts",
    summary: "All podcasts, latest additions first",
    description: "Includes categories, engagements, contributors and languages.",
    parameters: [page: Schemas.page_parameter()],
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument)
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

    total =
      from(p in Podcast, where: not p.blocked or is_nil(p.blocked))
      |> Repo.aggregate(:count)

    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_podcast_url(:index)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    podcasts =
      from(p in Podcast,
        order_by: [desc: :inserted_at],
        where: not p.blocked or is_nil(p.blocked),
        preload: [:categories, :languages, :engagements, :contributors],
        limit: ^size,
        offset: ^offset
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: podcasts,
      opts: [page: links, include: "categories,engagements,contributors,languages"]
    )
  end

  operation :show,
    operation_id: "getPodcast",
    summary: "A podcast with its episodes",
    description:
      "Includes a page of episodes (latest first) with their enclosures, categories, " <>
        "languages, engagements, contributors, recommendations and feeds.",
    parameters: [
      id: [in: :path, type: :integer, required: true, description: "Panoptikum ID"],
      page: Schemas.page_parameter("Pagination of the episodes")
    ],
    responses: [
      ok:
        Schemas.response("The podcast", Schemas.PodcastDocument,
          headers: %{
            "ETag" => %OpenApiSpex.Header{
              description: "MD5 hash of the content; a HEAD request returns it without the body",
              schema: %OpenApiSpex.Schema{type: :string}
            }
          }
        ),
      not_found:
        Schemas.response(
          "No such podcast; after a merge, `meta.new_id` of the error is the podcast's new ID",
          Schemas.ErrorDocument
        )
    ]

  def show(conn, %{"id" => id} = params, _user) do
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
      from(e in PanWeb.Episode, where: e.podcast_id == ^id)
      |> Repo.aggregate(:count)

    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_podcast_url(:show, id)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    podcast =
      Repo.get(Podcast, id)
      |> Repo.preload(
        episodes:
          from(e in Episode,
            order_by: [desc: e.publishing_date],
            offset: ^offset,
            limit: ^size
          )
      )
      |> Repo.preload([
        :categories,
        :languages,
        :engagements,
        :contributors,
        [recommendations: :user],
        :feeds,
        [episodes: :enclosures]
      ])

    if podcast do
      includes =
        "episodes.enclosures,categories,languages,engagements,contributors,recommendations,feeds"

      podcast_json =
        PanWeb.Api.PodcastView
        |> JaSerializer.format(podcast, conn, include: includes)
        |> Jason.encode!()

      conn
      |> add_etag_header(podcast_json)
      |> render("show.json-api",
        data: podcast,
        opts: [page: links, include: includes]
      )
    else
      send_not_found(conn, id)
    end
  end

  defp send_not_found(conn, id) do
    {detail, meta} = FormerPodcast.not_found(id)
    Helpers.send_error(conn, 404, "Not found", detail, meta)
  end

  defp record_errors(conn, _opts) do
    Plug.Conn.register_before_send(conn, fn
      %{status: status} = conn when status >= 400 ->
        error = conn.private[:api_error] || %{}

        podcast_id =
          case Integer.parse(conn.params["id"] || "") do
            {id, ""} -> id
            _ -> nil
          end

        ApiRequestError.record(
          podcast_id,
          Atom.to_string(action_name(conn)),
          status,
          error[:title],
          error[:detail]
        )

        conn

      conn ->
        conn
    end)
  end

  operation :trigger_update,
    operation_id: "updatePodcast",
    summary: "Update the data of a podcast from its feed",
    description: "Includes the same as the podcast itself. Possible every 5 minutes.",
    security: Schemas.token(),
    parameters: [
      id: Schemas.id_parameter(),
      page: Schemas.page_parameter("Pagination of the episodes")
    ],
    responses: [
      ok: Schemas.response("The podcast", Schemas.PodcastDocument),
      unauthorized: Schemas.unauthorized(),
      not_found:
        Schemas.not_found(
          "No such podcast; after a merge, `meta.new_id` of the error is the podcast's new ID"
        ),
      failed_dependency:
        Schemas.response(
          "The podcast is retired or paused; `meta` has the last error",
          Schemas.ErrorDocument
        ),
      too_many_requests:
        Schemas.response("The last update is less than 5 minutes ago", Schemas.ErrorDocument)
    ]

  def trigger_update(conn, %{"id" => id} = params, _user) do
    podcast = Repo.get(Podcast, id)

    cond do
      !podcast ->
        send_not_found(conn, id)

      podcast.retired ->
        Helpers.send_error(
          conn,
          424,
          "Podcast retired",
          "The podcast has been retired and is no longer updated automatically.",
          last_error_meta(podcast)
        )

      podcast.update_paused ->
        Helpers.send_error(
          conn,
          424,
          "Podcast paused",
          "The podcast is paused and we do not update it's data currently.",
          last_error_meta(podcast)
        )

      !podcast.manually_updated_at or
          time_shift(podcast.manually_updated_at, minutes: 5) |> in_the_past?() ->
        podcast
        |> Podcast.changeset(%{manually_updated_at: now()})
        |> Repo.update()

        Pan.Parser.Podcast.update_from_feed(podcast)
        show(conn, params, nil)

      true ->
        seconds =
          time_shift(podcast.manually_updated_at, minutes: 5)
          |> time_diff(now(), :seconds)

        Helpers.send_error(
          conn,
          429,
          "Too many requests",
          "The next update on this podcast is available in #{seconds} seconds."
        )
    end
  end

  operation :trigger_episode_update,
    operation_id: "updatePodcastEpisodes",
    summary: "Look for new episodes of a podcast",
    description: "Includes the same as the podcast itself. Possible every 5 minutes.",
    security: Schemas.token(),
    parameters: [
      id: Schemas.id_parameter(),
      page: Schemas.page_parameter("Pagination of the episodes")
    ],
    responses: [
      ok: Schemas.response("The podcast", Schemas.PodcastDocument),
      unauthorized: Schemas.unauthorized(),
      not_found:
        Schemas.not_found(
          "No such podcast; after a merge, `meta.new_id` of the error is the podcast's new ID"
        ),
      failed_dependency:
        Schemas.response(
          "The podcast is retired or paused; `meta` has the last error",
          Schemas.ErrorDocument
        ),
      too_many_requests:
        Schemas.response("The last update is less than 5 minutes ago", Schemas.ErrorDocument),
      gateway_timeout:
        Schemas.response("The feed can't be fetched or read", Schemas.ErrorDocument)
    ]

  def trigger_episode_update(conn, %{"id" => id} = params, _user) do
    podcast = Repo.get(Podcast, id)

    cond do
      !podcast ->
        send_not_found(conn, id)

      podcast.retired ->
        Helpers.send_error(
          conn,
          424,
          "Podcast retired",
          "The podcast has been retired and is no longer updated automatically.",
          last_error_meta(podcast)
        )

      podcast.update_paused ->
        Helpers.send_error(
          conn,
          424,
          "Podcast paused",
          "The podcast is paused and we do not update it's data currently.",
          last_error_meta(podcast)
        )

      true ->
        do_trigger_episode_update(conn, podcast, params)
    end
  end

  defp last_error_meta(podcast) do
    %{
      last_error_message: podcast.last_error_message,
      last_error_occured: podcast.last_error_occured
    }
  end

  defp do_trigger_episode_update(conn, podcast, params) do
    if !podcast.manually_updated_at or
         time_shift(podcast.manually_updated_at, minutes: 5) |> in_the_past?() do
      Podcast.changeset(podcast, %{manually_updated_at: now()})
      |> Repo.update()

      case Pan.Updater.Podcast.import_new_episodes(
             podcast,
             :not_forced,
             :no_failure_count_increase,
             :do_not_increase_update_interval
           ) do
        {:ok, _} -> show(conn, params, nil)
        {:error, message} -> send_504(conn, message)
      end
    else
      seconds =
        time_shift(podcast.manually_updated_at, minutes: 5)
        |> time_diff(now(), :seconds)

      Helpers.send_error(
        conn,
        429,
        "Too many requests",
        "The next update on this podcast is available in #{seconds} seconds."
      )
    end
  end

  operation :last_updated,
    operation_id: "listLastUpdatedPodcasts",
    summary: "Podcasts by their latest episode, newest first",
    parameters: [page: Schemas.page_parameter()],
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastOnlyListDocument)
    ]

  def last_updated(conn, params, _user) do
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
      from(p in Podcast,
        where:
          not p.blocked and
            not is_nil(p.latest_episode_publishing_date) and
            p.latest_episode_publishing_date < ^now()
      )
      |> Repo.aggregate(:count)

    total_pages = div(total - 1, size) + 1

    links =
      conn
      |> api_podcast_url(:last_updated)
      |> Helpers.pagination_links({page, size, total_pages}, conn)

    podcasts =
      from(p in Podcast,
        where:
          not p.blocked and
            not is_nil(p.latest_episode_publishing_date) and
            p.latest_episode_publishing_date < ^now(),
        order_by: [desc: :latest_episode_publishing_date],
        limit: ^size,
        offset: ^offset
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: podcasts,
      opts: [page: links]
    )
  end

  operation :most_subscribed,
    operation_id: "listMostSubscribedPodcasts",
    summary: "The 10 podcasts with the most subscriptions",
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastOnlyListDocument)
    ]

  def most_subscribed(conn, _params, _user) do
    podcasts =
      from(p in Podcast,
        where: not p.blocked or is_nil(p.blocked),
        order_by: [desc: p.subscriptions_count],
        limit: 10
      )
      |> Repo.all()

    render(conn, "index.json-api", data: podcasts)
  end

  operation :most_liked,
    operation_id: "listMostLikedPodcasts",
    summary: "The 10 podcasts with the most likes",
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastOnlyListDocument)
    ]

  def most_liked(conn, _params, _user) do
    podcasts =
      from(p in Podcast,
        where: not p.blocked or is_nil(p.blocked),
        order_by: [desc: p.likes_count],
        limit: 10
      )
      |> Repo.all()

    render(conn, "index.json-api", data: podcasts)
  end

  operation :search,
    operation_id: "searchPodcasts",
    summary: "Search podcasts",
    description: "Includes categories, engagements, contributors and languages.",
    parameters: [
      filter: Schemas.filter_parameter("science"),
      page: Schemas.page_parameter()
    ],
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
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
      Pan.Search.query(index: "podcasts", term: params["filter"], limit: size, offset: offset)

    if hits["total"] > 0 do
      total = Enum.min([hits["total"], 10_000])
      total_pages = div(total - 1, size) + 1

      links =
        conn
        |> api_podcast_url(:search)
        |> Helpers.pagination_links({page, size, total_pages}, conn)

      podcast_ids = Enum.map(hits["hits"], fn hit -> hit["_id"] end)

      podcasts =
        from(p in Podcast,
          where: p.id in ^podcast_ids,
          preload: [:categories, :languages, :engagements, :contributors]
        )
        |> Repo.all()

      render(conn, "index.json-api",
        data: podcasts,
        opts: [page: links, include: "categories,engagements,contributors,languages"]
      )
    else
      Helpers.send_error(
        conn,
        404,
        "Nothing found",
        "No matching podcasts found in the data base."
      )
    end
  end

  operation :i_like,
    operation_id: "listPodcastsILike",
    summary: "Podcasts you like",
    description: "By title. Includes categories, engagements, contributors and languages.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def i_like(conn, _params, user) do
    podcast_ids =
      from(l in Like,
        where: l.enjoyer_id == ^user.id and not is_nil(l.podcast_id),
        select: l.podcast_id
      )
      |> Repo.all()

    podcasts =
      from(p in Podcast,
        where: p.id in ^podcast_ids,
        order_by: :title,
        preload: [:categories, :engagements, :contributors, :languages]
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: podcasts,
      opts: [include: "categories,engagements,contributors,languages"]
    )
  end

  operation :i_follow,
    operation_id: "listPodcastsIFollow",
    summary: "Podcasts you follow",
    description: "By title. Includes categories, engagements, contributors and languages.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def i_follow(conn, _params, user) do
    user =
      Repo.get(User, user.id)
      |> Repo.preload(podcasts_i_follow: from(p in Podcast, order_by: p.title))

    podcasts =
      user.podcasts_i_follow
      |> Repo.preload([:categories, :engagements, :contributors, :languages])

    render(conn, "index.json-api",
      data: podcasts,
      opts: [include: "categories,engagements,contributors,languages"]
    )
  end

  operation :i_subscribed,
    operation_id: "listPodcastsISubscribed",
    summary: "Podcasts you subscribed to",
    description: "By title. Includes categories, engagements, contributors and languages.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def i_subscribed(conn, _params, user) do
    user =
      Repo.get(User, user.id)
      |> Repo.preload(podcasts_i_subscribed: from(p in Podcast, order_by: p.title))

    podcasts =
      user.podcasts_i_subscribed
      |> Repo.preload([:categories, :engagements, :contributors, :languages])

    render(conn, "index.json-api",
      data: podcasts,
      opts: [include: "categories,engagements,contributors,languages"]
    )
  end

  operation :also_listened_to,
    operation_id: "listPodcastsAlsoListenedTo",
    summary: "What subscribers of your podcasts also listen to",
    description:
      "Up to 10 podcasts, for example if you are looking for something new. Includes categories, engagements, contributors and languages.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def also_listened_to(conn, _params, user) do
    podcasts_subscribed_ids =
      from(s in Subscription,
        where: s.user_id == ^user.id,
        select: s.podcast_id
      )
      |> Repo.all()

    other_subscriber_ids =
      from(s in Subscription,
        where: s.podcast_id in ^podcasts_subscribed_ids,
        select: s.user_id
      )
      |> Repo.all()
      |> Enum.uniq()
      |> List.delete(user.id)

    podcast_ids =
      from(s in Subscription,
        join: p in assoc(s, :podcast),
        where:
          s.user_id in ^other_subscriber_ids and
            s.podcast_id not in ^podcasts_subscribed_ids,
        group_by: p.id,
        select: p.id,
        order_by: [desc: count(s.podcast_id)],
        limit: 10
      )
      |> Repo.all()

    podcasts =
      from(p in Podcast,
        where: p.id in ^podcast_ids,
        preload: [:categories, :engagements, :contributors, :languages]
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: podcasts,
      opts: [include: "categories,engagements,contributors,languages"]
    )
  end

  operation :also_liked,
    operation_id: "listPodcastsAlsoLiked",
    summary: "What others with your likes also like",
    description:
      "Up to 10 podcasts. Includes categories, engagements, contributors and languages.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Podcasts", Schemas.PodcastListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def also_liked(conn, _params, user) do
    podcast_i_like_ids =
      from(l in Like,
        where: l.enjoyer_id == ^user.id and not is_nil(l.podcast_id),
        select: l.podcast_id
      )
      |> Repo.all()

    users_also_liking =
      from(l in Like,
        where: l.podcast_id in ^podcast_i_like_ids,
        select: l.enjoyer_id
      )
      |> Repo.all()
      |> Enum.uniq()
      |> List.delete(user.id)

    podcast_ids =
      from(l in Like,
        join: p in assoc(l, :podcast),
        where:
          l.enjoyer_id in ^users_also_liking and
            l.podcast_id not in ^podcast_i_like_ids,
        group_by: p.id,
        select: p.id,
        order_by: [desc: count(l.podcast_id)],
        limit: 10
      )
      |> Repo.all()

    podcasts =
      from(p in Podcast,
        where: p.id in ^podcast_ids,
        preload: [:categories, :engagements, :contributors, :languages]
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: podcasts,
      opts: [include: "categories,engagements,contributors,languages"]
    )
  end
end
