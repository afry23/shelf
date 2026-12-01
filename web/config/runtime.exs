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
  # Behind a proxy that terminates TLS the app is told the address of the site (`server.public_url`): the host name
  # for the links, and the origin that the socket of a page may come from. Without it the address of the request
  # is used (`:conn`), which is right when the browser reaches the app directly.
  {url, check_origin} =
    case settings.server.public_url do
      nil ->
        {[
           host: System.get_env("PHX_HOST") || "localhost",
           port: settings.server.port,
           scheme: "http"
         ], :conn}

      public ->
        {ShelfWeb.Config.endpoint_url(public), ShelfWeb.Config.check_origin(public)}
    end

  config :shelf_web, ShelfWebWeb.Endpoint,
    server: true,
    url: url,
    secret_key_base: settings.server.secret_key_base,
    check_origin: check_origin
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
