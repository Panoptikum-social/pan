defmodule PanWeb.Api.OpmlController do
  use PanWeb, :controller
  use OpenApiSpex.ControllerSpecs
  alias OpenApiSpex.Schema
  use JaSerializer
  alias PanWeb.{Api.Helpers, Api.Schemas, Opml}
  import Pan.Parser.Helpers, only: [mark_if_deleted: 1]

  tags ["opml"]

  def action(conn, _) do
    apply(__MODULE__, action_name(conn), [conn, conn.params, conn.assigns.current_user])
  end

  operation :index,
    operation_id: "listOpmls",
    summary: "Your OPML files",
    description: "The files you uploaded. Includes you as the user.",
    security: Schemas.token(),
    responses: [
      ok: Schemas.response("OPML files", Schemas.OpmlListDocument),
      unauthorized: Schemas.unauthorized()
    ]

  def index(conn, _params, user) do
    opmls =
      from(o in Opml,
        where: o.user_id == ^user.id,
        preload: :user
      )
      |> Repo.all()

    render(conn, "index.json-api", data: opmls, opts: [include: "user"])
  end

  operation :show,
    operation_id: "getOpml",
    summary: "One of your OPML files",
    description: "Includes you as the user. The single object comes as a list with one entry.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The OPML file", Schemas.OpmlListDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("You have no such file")
    ]

  def show(conn, %{"id" => id}, user) do
    opml =
      from(o in Opml,
        where: o.user_id == ^user.id and o.id == ^id,
        limit: 1,
        preload: :user
      )
      |> Repo.all()

    if opml != [] do
      render(conn, "show.json-api", data: opml, opts: [include: "user"])
    else
      Helpers.send_404(conn)
    end
  end

  operation :create,
    operation_id: "uploadOpml",
    summary: "Upload an OPML file",
    description: "Only stores the file: import it afterwards.",
    security: Schemas.token(),
    request_body:
      {"The file", "multipart/form-data",
       %Schema{
         type: :object,
         properties: %{
           upload: %Schema{
             type: :string,
             format: :binary,
             example: "@/full/path/to/podcasts.opml"
           }
         },
         required: [:upload]
       }, required: true},
    responses: [
      ok: Schemas.response("The uploaded file", Schemas.OpmlDocument),
      unauthorized: Schemas.unauthorized(),
      precondition_failed: Schemas.response("No file in `upload`", Schemas.ErrorDocument),
      unprocessable_entity: Schemas.response("Invalid file", Schemas.ErrorDocument)
    ]

  def create(conn, %{"upload" => %Plug.Upload{} = upload}, user) do
    File.mkdir_p("/var/phoenix/pan-uploads/opml/#{user.id}")

    path =
      "/var/phoenix/pan-uploads/opml/#{user.id}/#{PanWeb.Upload.safe_filename(upload.filename)}"

    File.cp(upload.path, path)

    changeset =
      %Opml{
        content_type: upload.content_type,
        filename: PanWeb.Upload.safe_filename(upload.filename),
        path: path,
        user_id: user.id
      }
      |> Opml.changeset()

    case Repo.insert(changeset) do
      {:ok, opml} ->
        opml = Repo.preload(opml, :user)
        render(conn, "show.json-api", data: opml, opts: [include: "user"])

      {:error, changeset} ->
        conn
        |> put_status(422)
        |> render(:errors, data: changeset)
    end
  end

  def create(conn, _params, _user) do
    Helpers.send_error(conn, 412, "Precondition Failed", "No file provided")
  end

  operation :delete,
    operation_id: "deleteOpml",
    summary: "Delete one of your OPML files",
    description: "Feeds imported from it stay in the backlog.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The deleted file", Schemas.OpmlDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("You have no such file")
    ]

  def delete(conn, %{"id" => id}, user) do
    opml =
      from(o in Opml,
        where: o.id == ^id and o.user_id == ^user.id,
        preload: :user
      )
      |> Repo.one()

    case opml do
      %PanWeb.Opml{} ->
        File.rm(opml.path)

        opml =
          Repo.delete!(opml)
          |> mark_if_deleted()

        render(conn, "show.json-api", data: opml, opts: [include: "user"])

      nil ->
        Helpers.send_404(conn)
    end
  end

  operation :import,
    operation_id: "importOpml",
    summary: "Import the feeds of an OPML file",
    description:
      "Puts the feeds into the feed backlog, at most 1500 per file. Feeds you already suggested are skipped.",
    security: Schemas.token(),
    parameters: [id: Schemas.id_parameter()],
    responses: [
      ok: Schemas.response("The imported file", Schemas.OpmlDocument),
      unauthorized: Schemas.unauthorized(),
      not_found: Schemas.not_found("You have no such file"),
      unprocessable_entity:
        Schemas.response("The file can't be read or has too many feeds", Schemas.ErrorDocument)
    ]

  def import(conn, %{"id" => id}, user) do
    opml =
      from(o in Opml,
        where: o.id == ^id and o.user_id == ^user.id,
        preload: :user
      )
      |> Repo.one()

    case opml do
      %PanWeb.Opml{} ->
        case Pan.OpmlParser.Opml.parse(opml.path, user.id) do
          {:ok, _count} ->
            render(conn, "show.json-api", data: opml, opts: [include: "user"])

          {:error, message} ->
            Helpers.send_error(conn, 422, "OPML not imported", message)
        end

      nil ->
        Helpers.send_404(conn)
    end
  end
end
