defmodule PanWeb.Router do
  use PanWeb, :router
  import Phoenix.LiveDashboard.Router

  if Mix.env() == :dev do
    forward "/dev/mailbox", Plug.Swoosh.MailboxPreview
  end

  pipeline :browser do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {PanWeb.LayoutView, :root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
    plug(PanWeb.ContentSecurityPolicy)
    plug(PanWeb.Auth, repo: Pan.Repo)
    plug(PanWeb.Locale)
  end

  pipeline :browser_minimal_root_layout do
    plug(:accepts, ["html"])
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:put_root_layout, html: {PanWeb.LayoutView, :minimal_root})
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
    plug(PanWeb.ContentSecurityPolicy)
    plug(PanWeb.Auth, repo: Pan.Repo)
    plug(PanWeb.Locale)
  end

  # no CSRF protection needed: PanWeb.Api.Auth only accepts a token from the
  # Authorization header, which browsers don't send cross-site on their own
  # sobelow_skip ["Config.CSRF"]
  pipeline :json_api do
    plug(:accepts, ["json-api"])
    plug(:fetch_session)
    plug(:put_secure_browser_headers)
    plug(PanWeb.Api.Auth, repo: Pan.Repo)
  end

  pipeline :json_download do
    plug(:accepts, ["json-api"])
    plug(:fetch_session)
    plug(:fetch_live_flash)
    plug(:protect_from_forgery)
    plug(:put_secure_browser_headers)
    plug(PanWeb.Auth, repo: Pan.Repo)
    plug(PanWeb.Locale)
  end

  pipeline :api do
    plug(:accepts, ["json"])
    plug(OpenApiSpex.Plug.PutApiSpec, module: PanWeb.Api.ApiSpec)
  end

  pipeline :admin_layout do
    plug(:put_layout, html: {PanWeb.LayoutView, :admin})
    plug(PanWeb.Locale, force: "en")
  end

  # not in :json_api, which only accepts the JSON:API media type
  scope "/jsonapi" do
    pipe_through(:api)

    get("/openapi.json", OpenApiSpex.Plug.RenderSpec, [])
  end

  scope "/jsonapi", PanWeb.Api, as: :api do
    pipe_through(:json_api)

    resources("/alternate_feeds", AlternateFeedController, only: [:show])
    resources("/chapters", ChapterController, only: [:show])

    get("/categories/search", CategoryController, :search)
    resources("/categories", CategoryController, only: [:index, :show])

    resources("/enclosures", EnclosureController, only: [:show])
    resources("/engagements", EngagementController, only: [:show])

    get("/episodes/search", EpisodeController, :search)
    resources("/episodes", EpisodeController, only: [:index, :show])

    resources("/feeds", FeedController, only: [:show])
    resources("/gigs", GigController, only: [:show])
    resources("/languages", LanguageController, only: [:index, :show])

    get("/personas/search", PersonaController, :search)
    resources("/personas", PersonaController, only: [:index, :show])

    resources("/users", UserController, only: [:index, :show, :create])

    get("/recommendations/random", RecommendationController, :random)
    resources("/recommendations", RecommendationController, only: [:index, :show])

    get("/podcasts/search", PodcastController, :search)
    get("/podcasts/most_subscribed", PodcastController, :most_subscribed)
    get("/podcasts/most_liked", PodcastController, :most_liked)
    get("/podcasts/last_updated", PodcastController, :last_updated)
    resources("/podcasts", PodcastController, only: [:index, :show])

    resources("/likes", LikeController, only: [:show])
    resources("/follows", FollowController, only: [:show])
    resources("/subscriptions", SubscriptionController, only: [:show])

    get("/search", SearchController, :search)

    post("/login", SessionController, :login)
    post("/get_token", SessionController, :login)
  end

  scope "/jsonapi/pan", PanWeb.Api, as: :api do
    pipe_through([:json_api, :authenticate_api_user])

    post("/likes/toggle", LikeController, :toggle)
    post("/follows/toggle", FollowController, :toggle)
    post("/subscriptions/toggle", SubscriptionController, :toggle)
    post("/gigs/toggle", GigController, :toggle)

    resources("/recommendations", RecommendationController, only: [:create])
    get("/recommendations/my", RecommendationController, :my)

    get("/podcasts/:id/trigger_update", PodcastController, :trigger_update)
    get("/podcasts/:id/trigger_episode_update", PodcastController, :trigger_episode_update)

    get("/podcasts/i_follow", PodcastController, :i_follow)
    get("/podcasts/i_like", PodcastController, :i_like)
    get("/podcasts/i_subscribed", PodcastController, :i_subscribed)
    get("/podcasts/also_listened_to", PodcastController, :also_listened_to)
    get("/podcasts/also_liked", PodcastController, :also_liked)

    get("/categories/my", CategoryController, :my)
    post("/like_all_subscribed_podcasts", LikeController, :like_all_subscribed_podcasts)
    post("/follow_all_subscribed_podcasts", FollowController, :follow_all_subscribed_podcasts)

    post("/opmls/:id/import", OpmlController, :import)
    resources("/opmls", OpmlController, only: [:index, :show, :create, :delete])

    resources("/feed_backlogs", FeedBacklogController, only: [:show, :create])

    get("/users/my", UserController, :my)

    patch("/update_password", UserController, :update_password)
    put("/update_password", UserController, :update_password)
    patch("/update_user", UserController, :update_user)
    put("/update_user", UserController, :update_user)

    post("/personas/:id/claim", PersonaController, :claim)
    resources("/personas", PersonaController, only: [:update])
    post("/personas/:id/redirect", PersonaController, :redirect)
    post("/personas/:id/cancel_redirect", PersonaController, :cancel_redirect)

    resources("/delegations", DelegationController, only: [:show])
    post("/delegations/toggle", DelegationController, :toggle)
  end

  scope "/jsonapi/moderator", PanWeb.Api, as: :api do
    pipe_through([:json_api, :authenticate_api_moderator])
    # no moderator specific api routes defined yet
  end

  scope "/search", PanWeb do
    pipe_through([:browser])

    post("/", SearchFrontendController, :new)
    live("/:index/:term", Live.Search, :search, as: :search_frontend)
  end

  live_session :admin, on_mount: {PanWeb.Live.Auth, :admin} do
    scope "/admin", PanWeb do
      pipe_through([:browser, :authenticate_admin, :admin_layout])
      live("/", Live.Admin.Dashboard, :home, as: :dashboard)
      live("/sandbox", Live.Admin.Sandbox, :home, as: :sandbox)
      live("/podcasts/owners", Live.Admin.Podcast.Owners, :owners, as: :podcast)
      live("/podcasts/duplicates", Live.Admin.Podcast.Duplicates, :duplicates, as: :podcast)
      live("/translations", Live.Admin.Translations, :translations, as: :translations)

      live("/databrowser/:resource", Live.Admin.Databrowser.Index, :index, as: :databrowser)

      live("/databrowser/:resource/db_indices", Live.Admin.Databrowser.DbIndex, :db_indices,
        as: :databrowser
      )

      live(
        "/databrowser/:resource/schema_definition",
        Live.Admin.Databrowser.SchemaDefinition,
        :schema_definition,
        as: :databrowser
      )

      live("/databrowser/:resource/new", Live.Admin.Databrowser.New, :new, as: :databrowser)
      live("/databrowser/:resource/:id", Live.Admin.Databrowser.Show, :show, as: :databrowser)

      live("/databrowser/:resource/:id/edit", Live.Admin.Databrowser.Edit, :edit,
        as: :databrowser
      )

      live(
        "/databrowser/:resource/new/:first_column/:first_id/:second_column/:second_id",
        Live.Admin.Databrowser.NewAssociation,
        :new_association,
        as: :databrowser
      )

      live(
        "/databrowser/:owner/:owner_id/has_many/:association",
        Live.Admin.Databrowser.HasMany,
        :has_many,
        as: :databrowser
      )

      live(
        "/databrowser/:owner/:owner_id/many_to_many/:association",
        Live.Admin.Databrowser.ManyToMany,
        :many_to_many,
        as: :databrowser
      )

      live(
        "/databrowser/show_mediating/:resource/:first_column/:first_id/:second_column/:second_id/id",
        Live.Admin.Databrowser.ShowMediating,
        :show_mediating,
        as: :databrowser
      )

      live(
        "/databrowser/edit_mediating/:resource/:first_column/:first_id/:second_column/:second_id/id",
        Live.Admin.Databrowser.EditMediating,
        :edit_mediating,
        as: :databrowser
      )
    end
  end

  scope "/", PanWeb do
    pipe_through([:browser])

    live("/", Live.Home, :index, as: :page_frontend)
    post("/locale", LocaleController, :update)
    live("/communities", Live.Community.Index, :index, as: :community_frontend)
    live("/communities/:id", Live.Community.Show, :show, as: :community_frontend)
    live("/communities/:id/pads/:slug", Live.Pad.Show, :show, as: :pad_frontend)
    live("/categories", Live.Category.Tree, :index, as: :category_frontend)
    live("/categories/stats", Live.Category.StatsTree, :stats, as: :category_frontend)
    live("/categories/:id", Live.Category.Show, :show, as: :category_frontend)
    live("/categories/:id/stats", Live.Category.StatsShow, :show_stats, as: :category_frontend)

    live("/categories/:id/latest_episodes", Live.Category.LatestEpisodes, :latest_episodes,
      as: :category_frontend
    )

    get("/categories/:id/categorized", CategoryFrontendController, :categorized)

    get("/podcasts/liked", PodcastFrontendController, :liked)
    get("/podcasts/popular", PodcastFrontendController, :popular)
    live("/podcasts/:id", Live.Podcast.Show, :show, as: :podcast_frontend)
    live("/podcasts", Live.Podcast.Index, :index, as: :podcast_frontend)
    get("/podcasts/:id/feeds", PodcastFrontendController, :feeds)

    get("/qrcode/:code", QRCodeFrontendController, :generate)

    live("/episodes/:id", Live.Episode.Show, :show, as: :episode_frontend)
    live("/episodes", Live.Episode.Index, :index, as: :episode_frontend)

    live("/users/new", Live.User.New, :new, as: :user_frontend)
    live("/users/:id", Live.User.Show, :show, as: :user_frontend)
    resources("/users", UserFrontendController, only: [:index])

    get("/personas/:id/grant_access", PersonaFrontendController, :grant_access)
    get("/podcasts/:id/grant_ownership", PodcastFrontendController, :confirm_ownership)
    post("/podcasts/:id/grant_ownership", PodcastFrontendController, :grant_ownership)
    live("/personas", Live.Persona.Index, :index, as: :persona_frontend)
    resources("/personas", PersonaFrontendController, only: [:show])

    get("/forgot_password", UserController, :forgot_password)
    post("/request_login_link", UserController, :request_login_link)

    live("/sessions/new", Live.Session.New, :new, as: :session)
    resources("/sessions", SessionController, only: [:create, :delete])
    get("/sessions/login_via_token", SessionController, :login_via_token)
    post("/sessions/resend_verification", SessionController, :resend_verification)
    get("/sessions/verify_email", SessionController, :verify_email)
    get("/sessions/login_via_notice", SessionController, :login_via_notice)

    live("/recommendations", Live.Recommendation.Index, :index, as: :recommendation_frontend)

    live("/recommendations/random", Live.Recommendation.Random, :random,
      as: :recommendation_frontend
    )

    get("/vienna-beamers", MaintenanceController, :vienna_beamers)
    get("/2016/:month/:day/:file", MaintenanceController, :blog_2016)
    get("/2017/:month/:day/:file", MaintenanceController, :blog_2017)
    live("/docs/api", Live.Docs.Api, :overview, as: :docs)
    live("/docs/api/:section", Live.Docs.Api, :section, as: :docs)
    live("/:pid", Live.Persona.Show, :persona, as: :persona_frontend)
  end

  scope "/", PanWeb do
    pipe_through([:browser_minimal_root_layout])

    live("/episodes/:id/player", Live.Episode.Player, :player, as: :episode_frontend)

    live("/podcasts/:id/subscribe_button", Live.Podcast.Subscribe, :subscribe_button,
      as: :podcast_frontend
    )
  end

  scope "/mydata", PanWeb do
    pipe_through([:json_download])

    get("/download", UserJsonDownloadController, :download)
  end

  scope "/pan", PanWeb do
    pipe_through([:browser, :authenticate_user])

    post("/users/like_all_subscribed", UserFrontendController, :like_all_subscribed)
    post("/users/follow_all_subscribed", UserFrontendController, :follow_all_subscribed)
    get("/my_podcasts", UserFrontendController, :my_podcasts)
    get("/my_profile", UserFrontendController, :my_profile)
    get("/my_data", UserFrontendController, :my_data)
    delete("/delete_my_account", UserFrontendController, :delete_my_account)

    get("/edit", UserFrontendController, :edit)
    put("/update", UserFrontendController, :update)
    get("/edit_password", UserFrontendController, :edit_password)
    put("/update_password", UserFrontendController, :update_password)

    post("/personas/:id/claim", PersonaFrontendController, :claim)
    post("/podcasts/:id/claim", PodcastFrontendController, :claim)
    get("/personas/:id/warning", PersonaFrontendController, :warning)
    post("/personas/:id/connect", PersonaFrontendController, :connect)
    post("/personas/:id/disconnect", PersonaFrontendController, :disconnect)
    live("/personas/:id/edit", Live.Persona.Edit, :edit, as: :persona_frontend)

    live("/podcasts/:id/check_feed", Live.Podcast.CheckFeed, :check_feed, as: :podcast_frontend)

    resources("/opmls", OpmlFrontendController, only: [:new, :create, :index, :delete])
    post("/opmls/:id/import", OpmlFrontendController, :import)
    get("/opmls/:id/download", OpmlFrontendController, :download)

    resources("/feed_backlogs", FeedBacklogFrontendController, only: [:new, :create])

    get("/my_recommendations", RecommendationFrontendController, :my_recommendations)
    delete("/my_recommendations/delete_all", RecommendationFrontendController, :delete_all)
    resources("/recommendations", RecommendationFrontendController, only: [:create, :delete])

    delete("/subscriptions/", SubscriptionFrontendController, :delete_all)

    delete("/follows/unfollow_all_categories", FollowFrontendController, :unfollow_all_categories)
    delete("/follows/unfollow_all_personas", FollowFrontendController, :unfollow_all_personas)
    delete("/follows/unfollow_all_podcasts", FollowFrontendController, :unfollow_all_podcasts)
    delete("/follows/unfollow_all_users", FollowFrontendController, :unfollow_all_users)

    delete("/likes/unlike_all_categories", LikeFrontendController, :unlike_all_categories)
    delete("/likes/unlike_all_chapters", LikeFrontendController, :unlike_all_chapters)
    delete("/likes/unlike_all_episodes", LikeFrontendController, :unlike_all_episodes)
    delete("/likes/unlike_all_personas", LikeFrontendController, :unlike_all_personas)
    delete("/likes/unlike_all_podcasts", LikeFrontendController, :unlike_all_podcasts)
    delete("/likes/unlike_all_users", LikeFrontendController, :unlike_all_users)

    delete("/manifestations/delete_all", ManifestationFrontendController, :delete_all)
    resources("/manifestations", ManifestationFrontendController, only: [:delete])

    post("/personas/:id/toggle_delegation", PersonaFrontendController, :toggle_delegation)
    post("/personas/:id/cancel_redirect", PersonaFrontendController, :cancel_redirect)
    post("/personas/:id/redirect", PersonaFrontendController, :redirect)

    get("/invoices/:id/", InvoiceFrontendController, :download)
  end

  # Curators, moderators and admins; access per community is decided in the LiveViews.
  scope "/curator", PanWeb do
    pipe_through([:browser, :authenticate_curator])
    # not "/" itself: the persona catch-all "/:pid" would take "/curator"
    live("/my_curations", Live.Curation.Index, :index, as: :curation_frontend)
    live("/communities/:id", Live.Curation.Community, :community, as: :curation_frontend)

    live("/communities/:id/podcasts/:podcast_id", Live.Curation.Podcast, :podcast,
      as: :curation_frontend
    )
  end

  scope "/moderator", PanWeb do
    pipe_through([:browser, :authenticate_moderator])
    get("/my_moderations", ModerationFrontendController, :my_moderations)
    live("/curators", Live.Moderation.Curators, :curators, as: :moderation_frontend)
    live("/moderation/:id", Live.Moderation.Moderate, :moderation, as: :moderation_frontend)

    live("/moderation/:id/api_errors", Live.Moderation.ApiErrors, :api_errors,
      as: :moderation_frontend
    )

    live(
      "/moderation/:id/podcast/:podcast_id/episodes",
      Live.Moderation.EpisodeGrid,
      :episode_grid,
      as: :moderation_frontend
    )

    live("/moderation/:id/podcast/:podcast_id/feeds", Live.Moderation.FeedGrid, :feed_grid,
      as: :moderation_frontend
    )

    live("/moderation/:id/podcast/:podcast_id", Live.Moderation.EditPodcast, :edit_podcast,
      as: :moderation_frontend
    )

    live("/moderation/:id/episode/:episode_id", Live.Moderation.EditEpisode, :edit_episode,
      as: :moderation_frontend
    )

    live("/moderation/:id/feed/:feed_id", Live.Moderation.EditFeed, :edit_feed,
      as: :moderation_frontend
    )
  end

  scope "/admin", PanWeb do
    pipe_through([:browser, :authenticate_admin, :admin_layout])

    live_dashboard("/dashboard", metrics: PanWeb.Telemetry, csp_nonce_assign_key: :csp_nonce)
    post("/episodes/remove_duplicates", EpisodeController, :remove_duplicates)

    post(
      "/episodes/remove_javascript_from_shownotes",
      EpisodeController,
      :remove_javascript_from_shownotes
    )

    get("/personas/merge_candidates", PersonaController, :merge_candidates)
    get("/personas/merge_candidate_group", PersonaController, :merge_candidate_group)
    post("/personas/merge", PersonaController, :merge)
    resources("/personas", PersonaController, only: [:delete])

    get("/edit_password/:id", UserController, :edit_password)
    put("/update_password/:id", UserController, :update_password)

    get("/users/merge", UserController, :merge)
    live("/users/retention", Live.Admin.User.Retention, :retention, as: :user)
    post("/users/execute_merge", UserController, :execute_merge)

    post("/feeds/:id/make_only", FeedController, :make_only)

    post("/alternate_feeds/create_from_backlog", AlternateFeedController, :create_from_backlog)

    live("/categories/merge", Live.Admin.Category.Merge, :merge, as: :category)
    live("/communities/curators", Live.Admin.Community.Curators, :curators, as: :community)

    post("/backlog_feeds/subscribe", FeedBacklogController, :subscribe)
    post("/backlog_feeds/subscribe50", FeedBacklogController, :subscribe50)
    post("/backlog_feeds/import_100", FeedBacklogController, :import_100)
    post("/backlog_feeds/:id/import", FeedBacklogController, :import)
    delete("/feed_backlogs/delete_all", FeedBacklogController, :delete_all)
    resources("/backlog_feeds", FeedBacklogController)

    post("/opmls/:id/import", OpmlController, :import)
    live("/opmls", Live.Admin.Opml.Index, :index, as: :opml)
    resources("/opmls", OpmlController, only: [:new, :create, :show, :update, :edit, :delete])

    resources("/invoices", InvoiceController)

    post("/images/cache_missing", ImageController, :cache_missing)
    post("/images/remove_duplicates", ImageController, :remove_duplicates)
    resources("/images", ImageController, only: [:new, :create])

    post("/podcasts/:id/pause", PodcastController, :pause)
    post("/podcasts/:id/touch", PodcastController, :touch)
    post("/podcasts/:id/contributor_import", PodcastController, :contributor_import)
    post("/podcasts/:id/delta_import", PodcastController, :delta_import)
    post("/podcasts/:id/forced_delta_import", PodcastController, :forced_delta_import)
    post("/podcasts/:id/fix_owner", PodcastController, :fix_owner)
    post("/podcasts/:id/unretire", PodcastController, :unretire)
    post("/podcasts/fix_languages", PodcastController, :fix_languages)
    post("/podcasts/:id/update_from_feed", PodcastController, :update_from_feed)
    live("/podcasts/stale", Live.Admin.Podcast.Stale, :stale, as: :podcast)
    get("/podcasts/orphans", PodcastController, :orphans)
    post("/podcasts/assign_to_unsorted", PodcastController, :assign_to_unsorted)
    post("/podcasts/:id/update_counters/", PodcastController, :update_counters)
    post("/podcasts/update_missing_counters", PodcastController, :update_missing_counters)
    post("/podcasts/update_all_counters", PodcastController, :update_all_counters)

    post(
      "/podcasts/:id/remove_unwanted_references",
      PodcastController,
      :remove_unwanted_references
    )

    get("/podcasts/deprecated", PodcastController, :deprecated)
    resources("/podcasts", PodcastController, only: [:delete])

    post("/search/push_missing", SearchController, :push_missing)
    post("/search/reset_all", SearchController, :reset_all)
    post("/search/delete_orphans", SearchController, :delete_orphans)
    post("/search/migrate", SearchController, :migrate)

    get("/maintenance/stats", MaintenanceController, :stats)
    post("/maintenance/catch_up_thumbnailed", MaintenanceController, :catch_up_thumbnailed)

    post("/maintenance/clear_journal", MaintenanceController, :clear_journal)

    post("/maintenance/exception_notification", MaintenanceController, :exception_notification)
    post("/maintenance/fix_nils", MaintenanceController, :fix_nils)
    post("/maintenance/fix_nameless_personas", MaintenanceController, :fix_nameless_personas)
  end
end
