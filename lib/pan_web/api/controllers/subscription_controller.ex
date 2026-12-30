defmodule PanWeb.Api.SubscriptionController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema
  alias PanWeb.{Api.Helpers, Api.Schemas, Podcast, Subscription}
  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]

  tags ["subscriptions"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getSubscription",
    summary: "A subscription",
    description:
      "Only if the user shares subscriptions. Includes the user and the podcast. The single object comes as a list with one entry.",
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The subscription", Schemas.SubscriptionListDocument),
      not_found:
        Schemas.not_found("No such subscription, or the user doesn't share subscriptions")
    ]

  def show(conn, %{"id" => id}, _user) do
    subscription =
      from(s in Subscription,
        join: u in assoc(s, :user),
        where: s.id == ^id and u.share_subscriptions == true,
        limit: 1,
        preload: [:user, :podcast]
      )
      |> Repo.all()

    if subscription != [] do
      render(conn, "show.json-api",
        data: subscription,
        opts: [include: "user,podcast"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :toggle,
    operation_id: "toggleSubscription",
    summary: "Subscribe to a podcast or cancel the subscription",
    description: "`created` and `deleted` say what happened. Includes the podcast and you.",
    security: Schemas.token(),
    request_body: Schemas.body("The podcast", %{podcast_id: %Schema{type: :integer, example: 1}}),
    responses: [
      ok: Schemas.response("The subscription, created or deleted", Schemas.SubscriptionDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("No such podcast")
    ]

  def toggle(conn, %{"podcast_id" => podcast_id}, user) do
    case Repo.get(Podcast, podcast_id) do
      # podcast_id can be a string or, sent as JSON, a number
      %Podcast{id: id} ->
        {:ok, subscription} = Podcast.subscribe(id, user.id)

        subscription =
          subscription
          |> Repo.preload([:user, :podcast])
          |> mark_if_deleted()

        render(conn, "show.json-api", data: subscription, opts: [include: "user,podcast"])

      nil ->
        Helpers.send_404(conn)
    end
  end
end
