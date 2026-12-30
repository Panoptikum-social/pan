defmodule PanWeb.Api.Schemas do
  @moduledoc """
  Building blocks for the OpenAPI schemas of the JSON API.

  The schemas are strict on purpose: every attribute is required (its value may
  be null) and unknown ones are forbidden. So a field added to or removed from
  an API view fails the tests until the schema follows.
  """
  alias OpenApiSpex.{Reference, Schema}

  @media_type "application/vnd.api+json"

  @doc "A response for `operation/2`: description, media type and schema."
  def response(description, schema, opts \\ []), do: {description, @media_type, schema, opts}

  @doc "The `page[number]` and `page[size]` parameters of paginated endpoints."
  def page_parameter(description \\ "Pagination") do
    [
      in: :query,
      description: description,
      style: :deepObject,
      explode: true,
      schema: %Schema{
        type: :object,
        properties: %{
          number: %Schema{type: :integer, minimum: 1, default: 1},
          size: %Schema{type: :integer, minimum: 1, maximum: 1000, default: 10}
        }
      }
    ]
  end

  @doc """
  A JSON:API resource object. `relationships` are the names of its to-many
  relationships, or `{name, :one}` for a to-one relationship.
  """
  def resource(title, type, attributes, relationships \\ []) do
    object(title, %{
      id: %Schema{type: :string, example: "42"},
      type: %Schema{type: :string, enum: [type]},
      attributes: object(nil, Map.new(attributes, fn {key, kind} -> {key, attribute(kind)} end)),
      links: object(nil, %{self: %Schema{type: :string, format: :uri}})
    })
    |> put_relationships(relationships)
  end

  @doc "The top level of a response. `included` are the schemas that can occur in it."
  def document(title, data, included \\ []) do
    title
    |> object(%{data: data, jsonapi: jsonapi()})
    |> put_included(included)
  end

  @doc "Like `document/3`, for a list of resources; `links` only with pagination."
  def list_document(title, item, included \\ []) do
    title
    |> document(%Schema{type: :array, items: item}, included)
    |> put_optional(:links, pagination_links())
  end

  @doc "The pagination links; which ones are there depends on the page."
  def pagination_links do
    link = %Schema{type: :string, format: :uri}

    %{
      object(nil, %{self: link, first: link, prev: link, next: link, last: link})
      | required: [:self]
    }
  end

  @doc "An object that requires all of its properties and forbids others."
  def object(title, properties) do
    %Schema{
      title: title,
      type: :object,
      properties: properties,
      required: Map.keys(properties),
      additionalProperties: false
    }
  end

  @doc "Adds a property that isn't always there."
  def put_optional(%Schema{} = schema, key, property) do
    %{schema | properties: Map.put(schema.properties, key, property)}
  end

  def jsonapi do
    object(nil, %{version: %Schema{type: :string, enum: ["1.0"]}})
  end

  defp put_relationships(schema, []), do: schema

  defp put_relationships(schema, names) do
    relationships = object(nil, Map.new(names, &relationship/1))

    put_optional(schema, :relationships, %{
      relationships
      | required: nil,
        description: "Only the relationships whose resources are in `included`."
    })
  end

  defp put_included(schema, []), do: schema

  defp put_included(schema, included) do
    put_optional(schema, :included, %Schema{
      type: :array,
      items: %Schema{oneOf: included},
      description: "The related resources; missing if there are none."
    })
  end

  defp relationship({name, :one}),
    do: {name, object(nil, %{data: %{identifier() | nullable: true}})}

  defp relationship(name),
    do: {name, object(nil, %{data: %Schema{type: :array, items: identifier()}})}

  defp identifier do
    object(nil, %{id: %Schema{type: :string}, type: %Schema{type: :string}})
  end

  defp attribute(%Schema{} = schema), do: schema
  defp attribute(%Reference{} = reference), do: reference

  # naive datetimes without an offset, so not OpenAPI's "date-time" format
  defp attribute(:datetime) do
    %Schema{
      type: :string,
      nullable: true,
      pattern: ~r/^\d{4}-\d\d-\d\dT\d\d:\d\d:\d\d(\.\d+)?$/,
      description: "UTC, without an offset",
      example: "2026-12-30T14:15:00"
    }
  end

  defp attribute(:date), do: %Schema{type: :string, format: :date, nullable: true}
  defp attribute(:uuid), do: %Schema{type: :string, format: :uuid, nullable: true}
  defp attribute(type), do: %Schema{type: type, nullable: true}
end

defmodule PanWeb.Api.Schemas.ErrorDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias OpenApiSpex.Schema
  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    source = Schemas.object(nil, %{pointer: %Schema{type: :string}})

    error =
      nil
      |> Schemas.object(%{title: %Schema{type: :string}})
      |> Schemas.put_optional(:id, %Schema{type: :string})
      |> Schemas.put_optional(:detail, %Schema{type: :string})
      |> Schemas.put_optional(:status, %Schema{type: :integer, description: "HTTP status"})
      |> Schemas.put_optional(:code, %Schema{type: :integer, description: "Same as `status`"})
      |> Schemas.put_optional(:source, %{
        source
        | description: "The invalid parameter of a 422",
          example: %{pointer: "/data/attributes/bot-check"}
      })
      |> Schemas.put_optional(:meta, %Schema{type: :object})

    Schemas.object("ErrorDocument", %{
      errors: %Schema{type: :array, items: error, minItems: 1},
      jsonapi: Schemas.jsonapi()
    })
  end
end

defmodule PanWeb.Api.Schemas.UserRegistration do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias OpenApiSpex.Schema

  @impl true
  def schema do
    %Schema{
      title: "UserRegistration",
      type: :object,
      properties: %{
        name: %Schema{type: :string, minLength: 3, maxLength: 100},
        username: %Schema{type: :string, minLength: 3, maxLength: 30, description: "Unique"},
        email: %Schema{
          type: :string,
          format: :email,
          minLength: 5,
          maxLength: 100,
          description: "Unique"
        },
        password: %Schema{type: :string, format: :password, minLength: 10, maxLength: 100},
        password_confirmation: %Schema{
          type: :string,
          format: :password,
          description: "Same as `password`"
        },
        bot_check: %Schema{
          type: :string,
          enum: ["42"],
          description:
            "The answer to the sign-up form's question. Has to be the string `\"42\"`, " <>
              "the number `42` is rejected."
        },
        podcaster: %Schema{type: :boolean, default: false},
        share_subscriptions: %Schema{type: :boolean, default: false},
        share_follows: %Schema{type: :boolean, default: false}
      },
      required: [:name, :username, :email, :password, :password_confirmation, :bot_check],
      example: %{
        name: "Jane Doe",
        username: "janedoe",
        email: "jane@example.com",
        password: "a-long-secret",
        password_confirmation: "a-long-secret",
        bot_check: "42"
      }
    }
  end
end

defmodule PanWeb.Api.Schemas.MyUser do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource(
      "MyUser",
      "user",
      [
        name: :string,
        username: :string,
        email: :string,
        admin: :boolean,
        podcaster: :boolean,
        moderator: :boolean,
        "email-verified": :boolean,
        "share-subscriptions": :boolean,
        "share-follows": :boolean
      ],
      [:personas]
    )
  end
end

defmodule PanWeb.Api.Schemas.MyUserDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas.{MyUser, PlainPersona}

  @impl true
  def schema, do: PanWeb.Api.Schemas.document("MyUserDocument", MyUser, [PlainPersona])
end

defmodule PanWeb.Api.Schemas.Podcast do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource(
      "Podcast",
      "podcast",
      [
        title: :string,
        website: :string,
        description: :string,
        summary: :string,
        "image-title": :string,
        "orig-image-url": :string,
        "last-build-date": :datetime,
        "payment-link-title": :string,
        "payment-link-url": :string,
        explicit: :boolean,
        blocked: :boolean,
        "update-paused": :boolean,
        "update-intervall": :integer,
        "next-update": :datetime,
        retired: :boolean,
        "unique-identifier": :uuid,
        "episodes-count": :integer,
        "followers-count": :integer,
        "likes-count": :integer,
        "subscriptions-count": :integer,
        "latest-episode-publishing-date": :datetime,
        "publication-frequency": :number,
        "manually-updated-at": :datetime,
        "full-text": :boolean,
        "last-error-message": :string,
        "last-error-occured": :datetime
      ],
      [
        :episodes,
        :categories,
        :languages,
        :engagements,
        :contributors,
        :recommendations,
        :feeds
      ]
    )
  end
end

defmodule PanWeb.Api.Schemas.PodcastDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    "PodcastDocument"
    |> Schemas.document(Schemas.Podcast, [
      Schemas.PlainEpisode,
      Schemas.PlainEnclosure,
      Schemas.PlainCategory,
      Schemas.Language,
      Schemas.PlainEngagement,
      Schemas.PlainPersona,
      Schemas.PodcastRecommendation,
      Schemas.PlainFeed
    ])
    |> Schemas.put_optional(:links, %{
      Schemas.pagination_links()
      | description: "The pages of the podcast's episodes"
    })
  end
end

defmodule PanWeb.Api.Schemas.PodcastListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("PodcastListDocument", Schemas.Podcast, [
      Schemas.PlainCategory,
      Schemas.Language,
      Schemas.PlainEngagement,
      Schemas.PlainPersona
    ])
  end
end

defmodule PanWeb.Api.Schemas.PodcastOnlyListDocument do
  @moduledoc "A list of podcasts without `included`."
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema, do: Schemas.list_document("PodcastOnlyListDocument", Schemas.Podcast)
end

defmodule PanWeb.Api.Schemas.PlainEpisode do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource(
      "PlainEpisode",
      "episode",
      [
        "orig-link": :string,
        title: :string,
        "publishing-date": :datetime,
        description: :string,
        "deep-link": :string,
        duration: :string,
        subtitle: :string,
        summary: :string,
        "image-title": :string,
        "orig-image-url": :string,
        "duration-in-s": :integer
      ],
      [:enclosures]
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainEnclosure do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PlainEnclosure", "enclosure",
      "orig-url": :string,
      "file-size": :string,
      "enclosure-type": :string,
      guid: :string,
      "mime-type": :string
    )
  end
end

defmodule PanWeb.Api.Schemas.Category do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("Category", "category", [title: :string], [
      :children,
      {:parent, :one}
    ])
  end
end

defmodule PanWeb.Api.Schemas.CategoryListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("CategoryListDocument", Schemas.Category, [Schemas.PlainCategory])
  end
end

defmodule PanWeb.Api.Schemas.PlainCategory do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PlainCategory", "category", title: :string)
  end
end

defmodule PanWeb.Api.Schemas.Language do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("Language", "language",
      name: :string,
      shortcode: :string,
      emoji: :string
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainEngagement do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PlainEngagement", "engagement",
      from: :date,
      until: :date,
      comment: :string,
      role: :string,
      "persona-id": :integer,
      "podcast-id": :integer
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainPersona do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PlainPersona", "persona",
      pid: :string,
      name: :string,
      uri: :string,
      email: :string,
      description: :string,
      "long-description": :string,
      "orig-image-url": :string,
      "image-title": :string
    )
  end
end

defmodule PanWeb.Api.Schemas.PodcastRecommendation do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PodcastRecommendation", "recommendation",
      comment: :string,
      "user-name": :string,
      "inserted-at": :datetime
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainFeed do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  @impl true
  def schema do
    PanWeb.Api.Schemas.resource("PlainFeed", "feed",
      "self-link-title": :string,
      "self-link-url": :string,
      "next-page-url": :string,
      "prev-page-url": :string,
      "first-page-url": :string,
      "last-page-url": :string,
      "hub-link-url": :string,
      "feed-generator": :string
    )
  end
end
