import Config

# Pan.Repo and Pan.Mailer are configured in config/runtime.exs now
# (env-var driven, one convention shared with qa/prod).

config :pan, :environment, "dev"

# For development, we disable any cache and enable
# debugging and code reloading.
#
# The watchers configuration can be used to run external
# watchers to your application. For example, we use it
# with webpack to recompile .js and .css sources.
config :pan, PanWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: System.get_env("PORT") || 4000],
  debug_errors: true,
  code_reloader: true,
  check_origin: false,
  watchers: [
    # Start the esbuild watcher by calling Esbuild.install_and_run(:default, args)
    esbuild: {Esbuild, :install_and_run, [:pan, ~w(--sourcemap=inline --watch)]},
    tailwind: {Tailwind, :install_and_run, [:default, ~w(--watch)]}
  ]

# Watch static and templates for browser reloading.
config :pan, PanWeb.Endpoint,
  live_reload: [
    patterns: [
      ~r"priv/static/.*(js|css|png|jpeg|jpg|gif|svg)$",
      ~r"priv/gettext/.*(po)$",
      ~r"lib/pan_web/(live|views)/.*(ex|heex|js)$",
      ~r"lib/pan_web/templates/.*(eex|heex)$"
    ]
  ]

config :pan, :children, [
  Pan.Repo,
  PanWeb.Telemetry,
  {Phoenix.PubSub, name: :pan_pubsub, adapter: Phoenix.PubSub.PG2},
  {Registry, keys: :unique, name: Pan.PadRegistry},
  {DynamicSupervisor, name: Pan.PadSupervisor, strategy: :one_for_one},
  Pan.Search.ReflagQueue,
  PanWeb.Endpoint
]

# Rebuild the OpenAPI spec on every request, so it follows code changes
config :open_api_spex, :cache_adapter, OpenApiSpex.Plug.NoneCache

# Set a higher stacktrace during development.
config :phoenix, :stacktrace_depth, 20

# Initialize plugs at runtime for faster development compilation
config :phoenix, :plug_init_mode, :runtime
