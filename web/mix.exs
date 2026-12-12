defmodule ShelfWeb.MixProject do
  use Mix.Project

  def project do
    [
      app: :shelf_web,
      version: "0.1.0",
      elixir: "~> 1.18",
      elixirc_paths: elixirc_paths(Mix.env()),
      start_permanent: Mix.env() == :prod,
      aliases: aliases(),
      deps: deps(),
      compilers: [:phoenix_live_view] ++ Mix.compilers(),
      listeners: [Phoenix.CodeReloader]
    ]
  end

  # Configuration for the OTP application.
  #
  # Type `mix help compile.app` for more information.
  def application do
    [
      mod: {ShelfWeb.Application, []},
      extra_applications: [:logger, :runtime_tools, :ssl, :public_key]
    ]
  end

  def cli do
    [
      preferred_envs: [precommit: :test]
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
      {:phoenix, "~> 1.8.9"},
      {:phoenix_html, "~> 4.1"},
      {:phoenix_live_reload, "~> 1.2", only: :dev},
      {:phoenix_live_view, "~> 1.2.0"},
      {:lazy_html, ">= 0.1.0", only: :test},
      {:phoenix_live_dashboard, "~> 0.8.3"},
      {:esbuild, "~> 0.10", runtime: Mix.env() == :dev},
      {:tailwind, "~> 0.5", runtime: Mix.env() == :dev},
      {:heroicons,
       github: "tailwindlabs/heroicons",
       tag: "v2.2.0",
       sparse: "optimized",
       app: false,
       compile: false,
       depth: 1},
      {:daisyui,
       github: "saadeghi/daisyui",
       tag: "v5.5.20",
       sparse: "packages/bundle",
       app: false,
       compile: false,
       depth: 1},
      {:telemetry_metrics, "~> 1.0"},
      {:telemetry_poller, "~> 1.0"},
      {:jason, "~> 1.2"},
      {:dns_cluster, "~> 0.2.0"},
      {:bandit, "~> 1.5"},
      {:nimble_pool, "~> 1.2"},
      {:earmark, "~> 1.4"},
      {:html_sanitize_ex, "~> 1.4"},
      {:toml, "~> 0.7.0"},
      {:swoosh, "~> 1.31"},
      {:gen_smtp, "~> 1.3"},
      {:cabbage, "~> 0.4.1", only: :test},
      {:phoenix_test, "~> 0.14.0", only: :test, runtime: false}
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
      setup: ["deps.get", "assets.setup", "assets.build"],
      "assets.setup": [
        "tailwind.install --if-missing",
        "esbuild.install --if-missing",
        "cmd --cd assets npm ci --no-audit --no-fund",
        "assets.pdfjs"
      ],
      # The fonts, character maps, color profiles and decoders of pdf.js, served from /pdfjs/ (no network when reading).
      "assets.pdfjs": [
        "cmd mkdir -p priv/static/pdfjs",
        "cmd cp -R assets/node_modules/pdfjs-dist/standard_fonts assets/node_modules/pdfjs-dist/cmaps assets/node_modules/pdfjs-dist/iccs assets/node_modules/pdfjs-dist/wasm priv/static/pdfjs/"
      ],
      "assets.build": [
        "compile",
        "tailwind shelf_web",
        "esbuild shelf_web",
        "esbuild shelf_reader",
        "esbuild shelf_pdf_worker"
      ],
      "assets.deploy": [
        "tailwind shelf_web --minify",
        "esbuild shelf_web --minify",
        "esbuild shelf_reader --minify",
        "esbuild shelf_pdf_worker --minify",
        "assets.pdfjs",
        "phx.digest"
      ],
      precommit: ["compile --warnings-as-errors", "deps.unlock --unused", "format", "test"]
    ]
  end
end
