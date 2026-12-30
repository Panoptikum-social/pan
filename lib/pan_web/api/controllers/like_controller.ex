defmodule PanWeb.Api.LikeController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs

  alias PanWeb.{
    Api.Helpers,
    Api.Schemas,
    Category,
    Chapter,
    Episode,
    Like,
    Persona,
    Podcast,
    Subscription,
    User
  }

  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]

  # what can be the target of a toggle
  @targets [
    {"persona_id", Persona},
    {"user_id", User},
    {"chapter_id", Chapter},
    {"episode_id", Episode},
    {"podcast_id", Podcast},
    {"category_id", Category}
  ]
  @associations [:category, :enjoyer, :user, :podcast, :chapter, :persona, :episode]

  tags ["likes"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getLike",
    summary: "A like",
    description:
      "Includes what is liked and the `enjoyer`, the user who likes it. The single object comes as a list with one entry.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The like", Schemas.LikeListDocument),
      not_found: Schemas.not_found("No such like")
    ]

  def show(conn, %{"id" => id}, _user) do
    like =
      from(l in Like,
        where: l.id == ^id,
        limit: 1,
        preload: ^@associations
      )
      |> Repo.all()

    if like != [] do
      render(conn, "show.json-api",
        data: like,
        opts: [include: "category,enjoyer,user,podcast,chapter,persona,episode"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :toggle,
    operation_id: "toggleLike",
    summary: "Like something or take the like back",
    description:
      "Send the ID of one podcast, episode, chapter, persona, category or user. `created` and `deleted` say what happened. Includes what you liked.",
    security: Schemas.token(),
    request_body:
      Schemas.one_of_ids([
        :podcast_id,
        :episode_id,
        :chapter_id,
        :persona_id,
        :category_id,
        :user_id
      ]),
    responses: [
      ok: Schemas.response("The like, created or deleted", Schemas.LikeDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("Nothing with this ID"),
      precondition_failed: Schemas.response("None of the IDs", Schemas.ErrorDocument)
    ]

  # the ids can be strings or, sent as JSON, numbers
  def toggle(conn, params, user) do
    with {param, model} <- Enum.find(@targets, :none, fn {param, _} -> params[param] end),
         %{id: id} <- Repo.get(model, params[param]) do
      {:ok, like} = model.like(id, user.id)
      like = like |> Repo.preload(@associations) |> mark_if_deleted()

      render(conn, "show.json-api",
        data: like,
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

  operation :like_all_subscribed_podcasts,
    operation_id: "likeAllSubscribedPodcasts",
    summary: "Like all podcasts you subscribed to",
    description:
      "Returns all your likes of podcasts, with the podcasts and you as the `enjoyer`.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("Your likes of podcasts", Schemas.LikeListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def like_all_subscribed_podcasts(conn, _params, user) do
    subscribed_podcast_ids =
      Repo.all(
        from(s in Subscription,
          where: s.user_id == ^user.id,
          select: s.podcast_id
        )
      )

    liked_ids =
      from(l in Like,
        where: l.enjoyer_id == ^user.id and not is_nil(l.podcast_id),
        select: l.podcast_id
      )
      |> Repo.all()

    for id <- subscribed_podcast_ids do
      unless Enum.member?(liked_ids, id) do
        Podcast.like(id, user.id)
      end
    end

    likes =
      from(l in Like,
        where: l.enjoyer_id == ^user.id and not is_nil(l.podcast_id),
        preload: ^@associations
      )
      |> Repo.all()

    render(conn, "index.json-api",
      data: likes,
      opts: [include: "podcast,enjoyer"]
    )
  end
end
