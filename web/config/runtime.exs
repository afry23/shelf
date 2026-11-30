import Config

# The settings come from config.toml and the environment (see ShelfWeb.Config).
# SHELF_WEB_CONFIG names the file; /config/shelf-web/config.toml is the default.
settings = ShelfWeb.Config.load!(require_secret: config_env() == :prod)

config :shelf_web, :settings, settings

if System.get_env("PHX_SERVER") do
  config :shelf_web, ShelfWebWeb.Endpoint, server: true
end

if config_env() in [:dev, :prod] do
  config :shelf_web, ShelfWebWeb.Endpoint,
    http: [ip: ShelfWeb.Config.bind_ip(settings.server.bind), port: settings.server.port]
end

if config_env() == :prod do
  config :shelf_web, ShelfWebWeb.Endpoint,
    server: true,
    url: [
      host: System.get_env("PHX_HOST") || "localhost",
      port: settings.server.port,
      scheme: "http"
    ],
    secret_key_base: settings.server.secret_key_base,
    check_origin: :conn
end

if config_env() == :dev do
  # Reload browser tabs when matching files change.
  config :shelf_web, ShelfWebWeb.Endpoint,
    live_reload: [
      web_console_logger: true,
      patterns: [
        ~r"priv/static/(?!uploads/).*\.(js|css|png|jpeg|jpg|gif|svg)$"E,
        ~r"lib/shelf_web_web/router\.ex$"E,
        ~r"lib/shelf_web_web/(controllers|live|components)/.*\.(ex|heex)$"E
      ]
    ]
end
