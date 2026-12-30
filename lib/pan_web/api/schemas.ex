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

  @doc "The `email` attribute of personas (#804)."
  def persona_email do
    %Schema{
      type: :string,
      nullable: true,
      description:
        "Only your own personas show the address, if you send a token. Otherwise it is " <>
          "`redacted`, or `null` if the persona has none."
    }
  end

  @doc "The `filter` parameter of the searches."
  def filter_parameter(example),
    do: [
      in: :query,
      type: :string,
      required: true,
      description: "The search term",
      example: example
    ]

  @doc "The `id` in the path."
  def id_parameter,
    do: [in: :path, type: :integer, required: true, description: "Panoptikum ID"]

  @doc "For `security:` of an endpoint that needs a token."
  def token, do: [%{"token" => []}]

  @doc "The response without a valid token; `reasons` are further ones for a 401."
  def unauthorized(reasons \\ nil) do
    ["The token is missing, invalid or too old", reasons]
    |> Enum.reject(&is_nil/1)
    |> Enum.join("; or ")
    |> response(__MODULE__.ErrorDocument)
  end

  @doc "A request body of required properties, as JSON or form data."
  def body(description, properties) do
    {description, %{"application/json" => [], "application/x-www-form-urlencoded" => []},
     %Schema{type: :object, properties: properties, required: Map.keys(properties)},
     required: true}
  end

  @doc "The body of a toggle that takes one of several IDs."
  def one_of_ids(names) do
    [first | others] = names
    example = {first, %Schema{type: :integer, example: 1}}

    {"One of the IDs", %{"application/json" => [], "application/x-www-form-urlencoded" => []},
     %Schema{
       type: :object,
       properties: Map.new([example | Enum.map(others, &{&1, %Schema{type: :integer}})])
     }, required: true}
  end

  @doc "The response for an unknown ID."
  def not_found(description), do: response(description, __MODULE__.ErrorDocument)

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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema, do: Schemas.document("MyUserDocument", Schemas.MyUser, [Schemas.PlainPersona])
end

defmodule PanWeb.Api.Schemas.Podcast do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainEnclosure", "enclosure",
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("Category", "category", [title: :string], [
      :children,
      :podcasts,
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainCategory", "category", title: :string)
  end
end

defmodule PanWeb.Api.Schemas.Language do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("Language", "language",
      name: :string,
      shortcode: :string,
      emoji: :string
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainEngagement do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainEngagement", "engagement",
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainPersona", "persona",
      pid: :string,
      name: :string,
      uri: :string,
      email: Schemas.persona_email(),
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

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PodcastRecommendation", "recommendation",
      comment: :string,
      "user-name": :string,
      "inserted-at": :datetime
    )
  end
end

defmodule PanWeb.Api.Schemas.PlainFeed do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainFeed", "feed",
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

defmodule PanWeb.Api.Schemas.PlainPodcast do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainPodcast", "podcast",
      title: :string,
      website: :string,
      description: :string,
      "image-title": :string,
      "orig-image-url": :string,
      "latest-episode-publishing-date": :datetime
    )
  end
end

defmodule PanWeb.Api.Schemas.Episode do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Episode",
      "episode",
      [
        "orig-link": :string,
        title: :string,
        "publishing-date": :datetime,
        guid: :string,
        description: :string,
        shownotes: :string,
        "payment-link-title": :string,
        "payment-link-url": :string,
        "deep-link": :string,
        duration: :string,
        subtitle: :string,
        summary: :string,
        "like-count": :integer,
        "image-title": :string,
        "orig-image-url": :string,
        "duration-in-s": :integer
      ],
      [{:podcast, :one}, :chapters, :recommendations, :enclosures, :gigs, :contributors]
    )
  end
end

defmodule PanWeb.Api.Schemas.EpisodeDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("EpisodeDocument", Schemas.Episode, [
      Schemas.PlainPodcast,
      Schemas.PlainChapter,
      Schemas.PodcastRecommendation,
      Schemas.PlainEnclosure,
      Schemas.PlainGig,
      Schemas.PlainPersona
    ])
  end
end

defmodule PanWeb.Api.Schemas.EpisodeListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("EpisodeListDocument", Schemas.Episode, [
      Schemas.PlainPodcast,
      Schemas.PlainGig,
      Schemas.PlainPersona
    ])
  end
end

defmodule PanWeb.Api.Schemas.PlainGig do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainGig", "gig",
      "from-in-s": :integer,
      "until-in-s": :integer,
      comment: :string,
      "publishing-date": :datetime,
      role: :string,
      "self-proclaimed": :boolean,
      "persona-id": :integer,
      "episode-id": :integer,
      created: :boolean,
      deleted: :boolean
    )
  end
end

defmodule PanWeb.Api.Schemas.Chapter do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Chapter",
      "chapter",
      [
        start: :string,
        title: :string,
        "like-count": :integer
      ],
      [{:episode, :one}, :recommendations]
    )
  end
end

defmodule PanWeb.Api.Schemas.ChapterDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("ChapterDocument", Schemas.Chapter, [
      Schemas.PlainEpisode,
      Schemas.PodcastRecommendation
    ])
  end
end

defmodule PanWeb.Api.Schemas.PlainChapter do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainChapter", "chapter",
      start: :string,
      title: :string
    )
  end
end

defmodule PanWeb.Api.Schemas.Enclosure do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Enclosure",
      "enclosure",
      [
        "orig-url": :string,
        "file-size": :string,
        "enclosure-type": :string,
        guid: :string,
        "mime-type": :string
      ],
      [{:episode, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.EnclosureDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("EnclosureDocument", Schemas.Enclosure, [
      Schemas.PlainEpisode
    ])
  end
end

defmodule PanWeb.Api.Schemas.Feed do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Feed",
      "feed",
      [
        "self-link-title": :string,
        "self-link-url": :string,
        "next-page-url": :string,
        "prev-page-url": :string,
        "first-page-url": :string,
        "last-page-url": :string,
        "hub-link-url": :string,
        "feed-generator": :string
      ],
      [{:podcast, :one}, :"alternate-feeds"]
    )
  end
end

defmodule PanWeb.Api.Schemas.FeedDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("FeedDocument", Schemas.Feed, [
      Schemas.PlainPodcast,
      Schemas.PlainAlternateFeed
    ])
  end
end

defmodule PanWeb.Api.Schemas.AlternateFeed do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "AlternateFeed",
      "alternate_feed",
      [
        title: :string,
        "orig-url": :string
      ],
      [{:feed, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.AlternateFeedDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("AlternateFeedDocument", Schemas.AlternateFeed, [
      Schemas.PlainFeed
    ])
  end
end

defmodule PanWeb.Api.Schemas.PlainAlternateFeed do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource("PlainAlternateFeed", "alternate_feed",
      title: :string,
      "orig-url": :string
    )
  end
end

defmodule PanWeb.Api.Schemas.Persona do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Persona",
      "persona",
      [
        pid: :string,
        name: :string,
        uri: :string,
        email: Schemas.persona_email(),
        description: :string,
        "long-description": :string,
        "orig-image-url": :string,
        "image-title": :string
      ],
      [{:redirect, :one}, :delegates, :engagements, :podcasts, :gigs, :episodes]
    )
  end
end

defmodule PanWeb.Api.Schemas.PersonaDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("PersonaDocument", Schemas.Persona, [
      Schemas.PlainPersona,
      Schemas.PlainEngagement,
      Schemas.PlainPodcast,
      Schemas.PlainGig,
      Schemas.PlainEpisode
    ])
    |> Schemas.put_optional(:links, %{
      Schemas.pagination_links()
      | description: "The pages of the persona's gigs and episodes"
    })
  end
end

defmodule PanWeb.Api.Schemas.PersonaListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("PersonaListDocument", Schemas.Persona, [
      Schemas.PlainPersona
    ])
  end
end

defmodule PanWeb.Api.Schemas.PersonaSearchDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("PersonaSearchDocument", Schemas.Persona, [
      Schemas.PlainPersona,
      Schemas.PlainPodcast
    ])
  end
end

defmodule PanWeb.Api.Schemas.PersonaUpdate do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias OpenApiSpex.Schema

  @impl true
  def schema do
    %Schema{
      title: "PersonaUpdate",
      type: :object,
      properties: %{
        pid: %Schema{
          type: :string,
          maxLength: 255,
          description: "Unique, can't be empty; the address of the persona's page"
        },
        name: %Schema{type: :string, maxLength: 255, description: "Can't be empty"},
        uri: %Schema{type: :string, maxLength: 255, description: "Unique"},
        email: %Schema{type: :string, maxLength: 255},
        image_url: %Schema{type: :string, maxLength: 255},
        image_title: %Schema{type: :string, maxLength: 255},
        description: %Schema{
          type: :string,
          maxLength: 255,
          description: "Shown as the header of the persona's page"
        },
        long_description: %Schema{type: :string, description: "Markdown"},
        fediverse_address: %Schema{type: :string, maxLength: 255}
      },
      example: %{name: "My new name", uri: "https://example.com/me"}
    }
  end
end

defmodule PanWeb.Api.Schemas.Gig do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Gig",
      "gig",
      [
        "from-in-s": :integer,
        "until-in-s": :integer,
        comment: :string,
        "publishing-date": :datetime,
        role: :string,
        "self-proclaimed": :boolean,
        "persona-id": :integer,
        "episode-id": :integer,
        created: :boolean,
        deleted: :boolean
      ],
      [{:persona, :one}, {:episode, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.GigDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("GigDocument", Schemas.Gig, [
      Schemas.PlainPersona,
      Schemas.PlainEpisode
    ])
  end
end

defmodule PanWeb.Api.Schemas.Engagement do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Engagement",
      "engagement",
      [
        from: :date,
        until: :date,
        comment: :string,
        role: :string,
        "persona-id": :integer,
        "podcast-id": :integer
      ],
      [{:persona, :one}, {:podcast, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.EngagementDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("EngagementDocument", Schemas.Engagement, [
      Schemas.PlainPersona,
      Schemas.PlainPodcast
    ])
  end
end

defmodule PanWeb.Api.Schemas.Delegation do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Delegation",
      "delegation",
      [
        created: :boolean,
        deleted: :boolean
      ],
      [{:persona, :one}, {:delegate, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.DelegationDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("DelegationDocument", Schemas.Delegation, [
      Schemas.PlainPersona
    ])
  end
end

defmodule PanWeb.Api.Schemas.CategoryDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("CategoryDocument", Schemas.Category, [Schemas.PlainPodcast])
    |> Schemas.put_optional(:links, %{
      Schemas.pagination_links()
      | description: "The pages of the category's podcasts"
    })
  end
end

defmodule PanWeb.Api.Schemas.LanguageDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("LanguageDocument", Schemas.Language)
  end
end

defmodule PanWeb.Api.Schemas.LanguageListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("LanguageListDocument", Schemas.Language)
  end
end

defmodule PanWeb.Api.Schemas.Recommendation do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Recommendation",
      "recommendation",
      [
        comment: :string,
        "user-name": :string
      ],
      [{:podcast, :one}, {:episode, :one}, {:chapter, :one}, {:category, :one}, {:user, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.RecommendationDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("RecommendationDocument", Schemas.Recommendation, [
      Schemas.PlainPodcast,
      Schemas.PlainEpisode,
      Schemas.PlainChapter,
      Schemas.PlainCategory,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.RecommendationListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("RecommendationListDocument", Schemas.Recommendation, [
      Schemas.PlainPodcast,
      Schemas.PlainEpisode,
      Schemas.PlainChapter,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.User do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "User",
      "user",
      [
        name: :string,
        podcaster: :boolean,
        "share-subscriptions": :boolean,
        "share-follows": :boolean
      ],
      [:"podcasts-i-follow", :"podcasts-i-subscribed", :"users-i-like", :"categories-i-like"]
    )
  end
end

defmodule PanWeb.Api.Schemas.UserDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("UserDocument", Schemas.User, [
      Schemas.PlainPodcast,
      Schemas.PlainUser,
      Schemas.PlainCategory
    ])
  end
end

defmodule PanWeb.Api.Schemas.UserListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("UserListDocument", Schemas.User)
  end
end

defmodule PanWeb.Api.Schemas.PlainUser do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "PlainUser",
      "user",
      [
        name: :string,
        podcaster: :boolean,
        "share-subscriptions": :boolean,
        "share-follows": :boolean
      ],
      []
    )
  end
end

defmodule PanWeb.Api.Schemas.UserUpdate do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias OpenApiSpex.Schema
  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    registration = Schemas.UserRegistration.schema()
    flags = [:podcaster, :share_subscriptions, :share_follows]

    %Schema{
      title: "UserUpdate",
      type: :object,
      properties:
        registration.properties
        |> Map.take([:name, :username, :email])
        |> Map.merge(Map.new(flags, &{&1, %Schema{type: :boolean}})),
      example: %{name: "Jane Doe", share_follows: true}
    }
  end
end

defmodule PanWeb.Api.Schemas.PasswordUpdate do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias OpenApiSpex.Schema
  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    registration = Schemas.UserRegistration.schema()
    passwords = [:password, :password_confirmation]

    %Schema{
      title: "PasswordUpdate",
      type: :object,
      properties: Map.take(registration.properties, passwords),
      required: passwords,
      example: Map.take(registration.example, passwords)
    }
  end
end

defmodule PanWeb.Api.Schemas.Session do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    session =
      Schemas.resource("Session", "session",
        token: :string,
        "created-at": :datetime,
        "valid-for": :string,
        "valid-until": :datetime
      )

    %{
      session
      | properties: Map.delete(session.properties, :links),
        required: List.delete(session.required, :links)
    }
  end
end

defmodule PanWeb.Api.Schemas.SessionDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("SessionDocument", Schemas.Session)
  end
end

defmodule PanWeb.Api.Schemas.Like do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Like",
      "like",
      [
        created: :boolean,
        deleted: :boolean
      ],
      [
        {:podcast, :one},
        {:episode, :one},
        {:chapter, :one},
        {:persona, :one},
        {:category, :one},
        {:enjoyer, :one},
        {:user, :one}
      ]
    )
  end
end

defmodule PanWeb.Api.Schemas.LikeDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("LikeDocument", Schemas.Like, [
      Schemas.PlainPodcast,
      Schemas.PlainEpisode,
      Schemas.PlainChapter,
      Schemas.PlainPersona,
      Schemas.PlainCategory,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.LikeListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("LikeListDocument", Schemas.Like, [
      Schemas.PlainPodcast,
      Schemas.PlainEpisode,
      Schemas.PlainChapter,
      Schemas.PlainPersona,
      Schemas.PlainCategory,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.Follow do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Follow",
      "follow",
      [
        created: :boolean,
        deleted: :boolean
      ],
      [{:podcast, :one}, {:persona, :one}, {:category, :one}, {:follower, :one}, {:user, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.FollowDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("FollowDocument", Schemas.Follow, [
      Schemas.PlainPodcast,
      Schemas.PlainPersona,
      Schemas.PlainCategory,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.FollowListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("FollowListDocument", Schemas.Follow, [
      Schemas.PlainPodcast,
      Schemas.PlainPersona,
      Schemas.PlainCategory,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.Subscription do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Subscription",
      "subscription",
      [
        created: :boolean,
        deleted: :boolean
      ],
      [{:podcast, :one}, {:user, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.SubscriptionDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("SubscriptionDocument", Schemas.Subscription, [
      Schemas.PlainPodcast,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.SubscriptionListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("SubscriptionListDocument", Schemas.Subscription, [
      Schemas.PlainPodcast,
      Schemas.PlainUser
    ])
  end
end

defmodule PanWeb.Api.Schemas.Opml do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "Opml",
      "opml",
      [
        "content-type": :string,
        filename: :string,
        "inserted-at": :datetime,
        deleted: :boolean
      ],
      [{:user, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.OpmlDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("OpmlDocument", Schemas.Opml, [Schemas.PlainUser])
  end
end

defmodule PanWeb.Api.Schemas.OpmlListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("OpmlListDocument", Schemas.Opml, [Schemas.PlainUser])
  end
end

defmodule PanWeb.Api.Schemas.FeedBacklog do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.resource(
      "FeedBacklog",
      "feed_backlog",
      [
        "orig-url": :string,
        "feed-generator": :string,
        "in-progress": :boolean
      ],
      [{:user, :one}]
    )
  end
end

defmodule PanWeb.Api.Schemas.FeedBacklogDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.document("FeedBacklogDocument", Schemas.FeedBacklog, [Schemas.PlainUser])
  end
end

defmodule PanWeb.Api.Schemas.FeedBacklogListDocument do
  @moduledoc false
  @behaviour OpenApiSpex.Schema

  alias PanWeb.Api.Schemas

  @impl true
  def schema do
    Schemas.list_document("FeedBacklogListDocument", Schemas.FeedBacklog, [Schemas.PlainUser])
  end
end
