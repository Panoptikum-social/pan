defmodule PanWeb.Api.FeedBacklogController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema
  alias PanWeb.{Api.Helpers, Api.Schemas, FeedBacklog}
  use JaSerializer

  tags ["backlog"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :show,
    operation_id: "getBacklogFeed",
    summary: "A feed you suggested",
    description: "Includes you as the user. The single object comes as a list with one entry.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The feed in the backlog", Schemas.FeedBacklogListDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("You have no such feed in the backlog")
    ]

  def show(conn, %{"id" => id}, user) do
    feed_backlog =
      from(f in FeedBacklog,
        where:
          f.user_id == ^user.id and
            f.id == ^id,
        limit: 1,
        preload: :user
      )
      |> Repo.all()

    if feed_backlog != [] do
      render(conn, "show.json-api",
        data: feed_backlog,
        opts: [include: "user"]
      )
    else
      Helpers.send_404(conn)
    end
  end

  operation :create,
    operation_id: "suggestFeed",
    summary: "Suggest a podcast",
    description: "Puts the address of its feed into the backlog. Includes you as the user.",
    security: Schemas.token(),
    request_body:
      Schemas.body("The feed", %{
        url: %Schema{
          type: :string,
          maxLength: 255,
          example: "https://example.com/feed.xml",
          description: "http or https"
        }
      }),
    responses: [
      ok: Schemas.response("The feed in the backlog", Schemas.FeedBacklogDocument),
      unauthorized: Schemas.unauthorized(),
      unprocessable_entity: Schemas.response("Not a valid address", Schemas.ErrorDocument)
    ]

  def create(conn, %{"url" => url}, user) do
    changeset =
      %FeedBacklog{user_id: user.id}
      |> FeedBacklog.changeset(%{url: url})

    case Repo.insert(changeset) do
      {:ok, feed_backlog} ->
        feed_backlog = Repo.preload(feed_backlog, :user)

        conn
        |> render("show.json-api",
          data: feed_backlog,
          opts: [include: "user"]
        )

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> render(:errors, data: changeset)
    end
  end
end
