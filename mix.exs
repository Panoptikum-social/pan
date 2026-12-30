defmodule Pan.MixProject do
  use Mix.Project

  def project do
    [
      app: :pan,
      version: "1.0.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      compilers: Mix.compilers(),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      listeners: [Phoenix.CodeReloader],
      usage_rules: usage_rules()
    ]
  end

  # `mix usage_rules.sync` rewrites only the part of CLAUDE.md between the
  # usage-rules markers; sub-rules (e.g. phoenix:liveview) are included.
  defp usage_rules do
    [
      file: "CLAUDE.md",
      usage_rules: [
        {:mdex, link: :markdown},
        {:igniter, link: :markdown},
        {:claude, link: :markdown},
        {:usage_rules, link: :markdown},
        {:phoenix, link: :markdown},
        {:sobelow, link: :markdown}
      ]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {Pan.Application, []},
      extra_applications: [:logger, :runtime_tools, :os_mon]
    ]
  end

  # Specifies which paths to compile per environment.
  defp elixirc_paths(:test), do: ["lib", "test/support"]
  defp elixirc_paths(_), do: ["lib"]

  # Specifies your project dependencies.
  #
  # Type `mix help deps` for examples and options.
  defp deps do
    [
      {:tidewave, "~> 0.4", only: [:dev]},
      {:usage_rules, "~> 1.3", only: [:dev]},
      # web framework
      {:phoenix, "~> 1.8.1"},
      # phoenix support for ecto
      {:phoenix_ecto, "~> 4.7"},
      # ecto sql adapter
      {:ecto_sql, "~> 3.14.0"},
      # database adapter
      {:postgrex, "~> 0.22"},
      # reactive view layer
      {:phoenix_live_view, "~> 1.2.10"},
      # HTML parser
      {:floki, "~> 0.38.0"},
      # classic view layer
      {:phoenix_html, "~> 4.4"},
      # live metrics dashboard
      {:phoenix_live_dashboard, "~> 0.9.0"},
      # phoenix classic views
      {:phoenix_view, "~> 2.0.2"},
      # Providing postgres stats for liveview
      {:ecto_psql_extras, "~> 0.6"},
      # telemetry_metrics
      {:telemetry_metrics, "~> 1.2.0"},
      # telemetry poller
      {:telemetry_poller, "~> 1.3.0"},
      # i18n library
      {:gettext, "~> 1.0.2"},
      # web server
      {:bandit, "~> 1.0"},
      # algorithm used for comeonin
      {:bcrypt_elixir, "~> 3.0"},
      # time conversion
      {:timex, "~> 4.0"},
      # http client
      {:httpoison, "~> 3.0"},
      # XML parser
      {:quinn, "~> 1.1"},
      # feed compliance checker (separate project)
      {:check_my_feed, "~> 0.6.0"},
      # UUID creation
      {:uuid, "~> 1.1"},
      # sanitizing html input (shownotes)
      {:html_sanitize_ex, "~> 1.4"},
      # mailing
      {:swoosh, "~> 1.21"},
      {:gen_smtp, "~> 1.3.0"},
      # Markdown parser
      {:mdex, "~> 0.16"},
      # the parser behind mdex (NIF, precompiled)
      {:mdex_native, "~> 0.5"},
      # Jsonapi.org serializer
      {:ja_serializer, "~> 0.15"},
      # OpenAPI 3 spec of the JSON API, generated from the controllers
      {:open_api_spex, "~> 3.22"},
      # See https://github.com/nurugger07/inflex/pull/99, why we have to pull this from githab
      {:inflex, github: "warmwaffles/inflex", branch: "master", override: true},
      # Unicode converter
      {:iconv, "~> 1.0.12"},
      # Imagemagick wrapper
      {:mogrify, "~> 0.7"},
      # QR Code generation
      {:eqrcode, "~> 0.2.1"},
      # Creating a pidfile
      {:pid_file, "~> 0.2"},
      # Yjs CRDT for collaboratively edited community pads (NIF, precompiled)
      {:y_ex, "~> 0.13.0"},

      # Mix task invoking esbuild
      {:esbuild, "~> 0.10.0", runtime: Mix.env() == :dev},
      # live browser page reload on code changes
      {:phoenix_live_reload, "~> 1.7.0", only: :dev},
      # CSS Framework
      {:tailwind, "~> 0.5.1", runtime: Mix.env() == :dev},
      # Code analysis
      {:credo, "~> 1.5", only: [:dev, :test]},
      # security-focused static analysis (mix sobelow)
      {:sobelow, "~> 0.16", only: [:dev, :test], runtime: false},
      # codegen/installer framework, required by the claude package's installer
      {:igniter, "~> 0.8", only: [:dev, :test]},
      # Claude Code project integration (hooks, MCP servers incl. Tidewave, CLAUDE.md usage rules)
      {:claude, "~> 0.5.3", only: [:dev, :test]},
      # DOM parser required by Phoenix.LiveViewTest (live/2, render/1, ...)
      {:lazy_html, ">= 0.1.0", only: :test},
      # real local HTTP server for feed download/redirect tests
      {:test_server, "~> 0.1.22", only: :test}
    ]
  end

  # Aliases are shortcuts or tasks specific to the current project.
  # For example, to install project dependencies and perform other setup tasks, run:
  #
  #     $ mix setup
  #
  # See the documentation for `Mix` for more info on aliases.
  defp aliases do
    [
      setup: ["deps.get", "ecto.setup", "cmd npm install --prefix assets"],
      "ecto.setup": ["ecto.create", "ecto.migrate", "run priv/repo/seeds.exs"],
      "ecto.reset": ["ecto.drop", "ecto.setup"],
      test: ["ecto.create --quiet", "ecto.migrate --quiet", "test"],
      "assets.deploy": ["tailwind default --minify", "esbuild pan --minify", "phx.digest"]
    ]
  end
end
