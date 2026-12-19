import Config

# Configure your database
#
# The MIX_TEST_PARTITION environment variable can be used
# to provide built-in test partitioning in CI environment.
# Run `mix help test` for more information.
config :pan, Pan.Repo,
  username: "postgres",
  password: "postgres",
  database: "pan_test#{System.get_env("MIX_TEST_PARTITION")}",
  hostname: "localhost",
  pool: Ecto.Adapters.SQL.Sandbox

# We don't run a server during test.
config :pan, PanWeb.Endpoint,
  http: [port: 4002],
  server: false

# Only the infrastructure controller/LiveView tests need to start the app -
# no background jobs (feed imports, image caching, search indexing), so
# tests stay fast and don't depend on external services like Manticore.
config :pan, :children, [
  Pan.Repo,
  PanWeb.Telemetry,
  {Phoenix.PubSub, name: :pan_pubsub, adapter: Phoenix.PubSub.PG2},
  {Registry, keys: :unique, name: Pan.PadRegistry},
  {DynamicSupervisor, name: Pan.PadSupervisor, strategy: :one_for_one},
  Pan.Search.ReflagQueue,
  PanWeb.Endpoint
]

# Code under test that updates the search index must not reach the dev
# Manticore on localhost:9308 (sandbox ids would hit real dev docs);
# Manticore.post/3 returns the connection error instead of raising.
config :pan, :manticore_url, "http://localhost:1"

# Print only warnings and errors during test
config :logger, level: :warning

config :pan, Pan.Mailer, adapter: Swoosh.Adapters.Test

# re-flagging for search only on Pan.Search.ReflagQueue.flush/0, nothing runs
# after a test's sandbox owner has exited
config :pan, Pan.Search.ReflagQueue, manual: true

# sign-up bot filter (#754): tests submit right after mount; the bot-filter
# tests set it explicitly
config :pan, :signup_min_seconds, 0
