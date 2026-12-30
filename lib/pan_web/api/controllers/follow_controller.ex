defmodule PanWeb.Api.FollowController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs
  alias PanWeb.{Api.Helpers, Api.Schemas, Category, Follow, Persona, Podcast, Subscription, User}
  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]

  # what can be the target of a toggle
  @targets [
    {"persona_id", Persona},
    {"user_id", User},
    {"podcast_id", Podcast},
    {"category_id", Category}
  ]
  @associations [:category, :follower, :user, :podcast, :persona]

  tags ["follows"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getFollow",
    summary: "A follow",
    description:
      "Only if the user shares follows. Includes what is followed and the `follower`. The single object comes as a list with one entry.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The follow", Schemas.FollowListDocument),
      not_found: Schemas.not_found("No such follow, or the user doesn't share follows")
    ]

  def show(conn, %{"id" => id}, _user) do
    follow =
      from(f in Follow,
        join: u in assoc(f, :follower),
        where: f.id == ^id and u.share_follows == true,
        limit: 1,
        preload: ^@associations
      )
      |> Repo.all()

    if follow != [] do
      render(conn, "show.json-api",
        data: follow,
        opts: [include: "category,follower,user,podcast,persona"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :toggle,
    operation_id: "toggleFollow",
    summary: "Follow something or stop following it",
    description:
      "Send the ID of one podcast, persona, category or user. `created` and `deleted` say what happened. Includes what you follow.",
    security: Schemas.token(),
    request_body: Schemas.one_of_ids([:podcast_id, :persona_id, :category_id, :user_id]),
    responses: [
      ok: Schemas.response("The follow, created or deleted", Schemas.FollowDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("Nothing with this ID"),
      precondition_failed: Schemas.response("None of the IDs", Schemas.ErrorDocument)
    ]

  # the ids can be strings or, sent as JSON, numbers
  def toggle(conn, params, user) do
    with {param, model} <- Enum.find(@targets, :none, fn {param, _} -> params[param] end),
         %{id: id} <- Repo.get(model, params[param]) do
      {:ok, follow} = model.follow(id, user.id)
      follow = follow |> Repo.preload(@associations) |> mark_if_deleted()

      render(conn, "show.json-api",
        data: follow,
        opts: [include: String.replace_suffix(param, "_id", "")]
      )
    else
      :none ->
        names = Enum.map_join(@targets, ", ", &elem(&1, 0))

        Helpers.send_error(
          conn,
          412,
          "Precondition Failed",
          "Expecting one parameter of #{names}"
        )

      nil ->
        Helpers.send_404(conn)
    end
  end

  operation :follow_all_subscribed_podcasts,
    operation_id: "followAllSubscribedPodcasts",
    summary: "Follow all podcasts you subscribed to",
    description:
      "Returns all your follows of podcasts, with the podcasts and you as the `follower`.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Your follows of podcasts", Schemas.FollowListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def follow_all_subscribed_podcasts(conn, _params, user) do
    subscribed_podcast_ids =
      from(s in Subscription,
        where: s.user_id == ^user.id,
        select: s.podcast_id
      )
      |> Repo.all()

    followed_ids =
      from(f in Follow,
        where:
          f.follower_id == ^user.id and
            not is_nil(f.podcast_id),
        select: f.podcast_id
      )
      |> Repo.all()

    for id <- subscribed_podcast_ids do
      unless Enum.member?(followed_ids, id) do
        Podcast.follow(id, user.id)
      end
    end

    follows =
      from(f in Follow,
        where:
          f.follower_id == ^user.id and
            not is_nil(f.podcast_id),
        preload: ^@associations
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: follows,
      opts: [include: "follower,podcast"]
    )
  end
end
