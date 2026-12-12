# This file is responsible for configuring your application
# and its dependencies with the aid of the Config module.
#
# This configuration file is loaded before any dependency and
# is restricted to this project.

# General application configuration
import Config

config :shelf_web,
  generators: [timestamp_type: :utc_datetime]

# Configure the endpoint
config :shelf_web, ShelfWebWeb.Endpoint,
  url: [host: "localhost"],
  adapter: Bandit.PhoenixAdapter,
  render_errors: [
    formats: [html: ShelfWebWeb.ErrorHTML, json: ShelfWebWeb.ErrorJSON],
    layout: false
  ],
  pubsub_server: ShelfWeb.PubSub,
  live_view: [signing_salt: "SsE10jOj"]

# Send to Kindle (F-APP-25) talks SMTP only, so Swoosh needs no HTTP client.
config :swoosh, api_client: false, local: false
config :shelf_web, :mail_adapter, Swoosh.Adapters.SMTP

# Upload to Drive (F-APP-27): the program that copies the file, looked up on the PATH.
config :shelf_web, :rclone, "rclone"

# Configure LiveView
config :phoenix_live_view,
  # the attribute set on all root tags. Used for Phoenix.LiveView.ColocatedCSS.
  root_tag_attribute: "phx-r"

# Configure esbuild (the version is required)
config :esbuild,
  version: "0.25.4",
  shelf_web: [
    args:
      ~w(js/app.js --bundle --target=es2022 --outdir=../priv/static/assets/js --external:/fonts/* --external:/images/* --alias:@=.),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ],
  # The reader (foliate-js, pdf.js) is a script of its own that the page loads when a book is opened.
  shelf_reader: [
    args:
      ~w(js/reader/index.js --bundle --target=es2022 --format=iife --outfile=../priv/static/assets/js/reader.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../assets/node_modules", __DIR__)}
  ],
  shelf_pdf_worker: [
    args:
      ~w(js/reader/pdf_worker.js --bundle --target=es2022 --format=iife --outfile=../priv/static/assets/js/pdf.worker.js),
    cd: Path.expand("../assets", __DIR__),
    env: %{"NODE_PATH" => Path.expand("../assets/node_modules", __DIR__)}
  ]

# Configure tailwind (the version is required)
config :tailwind,
  version: "4.3.0",
  shelf_web: [
    args: ~w(
      --input=assets/css/app.css
      --output=priv/static/assets/css/app.css
    ),
    cd: Path.expand("..", __DIR__),
    env: %{"NODE_PATH" => [Path.expand("../deps", __DIR__), Mix.Project.build_path()]}
  ]

# Configure Elixir's Logger
config :logger, :default_formatter,
  format: "$time $metadata[$level] $message\n",
  metadata: [:request_id]

# Use Jason for JSON parsing in Phoenix
config :phoenix, :json_library, Jason

# Import environment specific config. This must remain at the bottom
# of this file so it overrides the configuration defined above.
import_config "#{config_env()}.exs"
