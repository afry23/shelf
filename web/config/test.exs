import Config

# We don't run a server during test. If one is required,
# you can enable the server option below.
config :shelf_web, ShelfWebWeb.Endpoint,
  http: [ip: {127, 0, 0, 1}, port: 4002],
  secret_key_base: "dYKO2moslzjtqi5ww7gbgol4jMQEWLboPLWzc6j8snr2EvQaNqlC0GSuuWVHG75a",
  server: false

# Print only warnings and errors during test
config :logger, level: :warning

# Initialize plugs at runtime for faster test compilation
config :phoenix, :plug_init_mode, :runtime

# Enable helpful, but potentially expensive runtime checks
config :phoenix_live_view,
  enable_expensive_runtime_checks: true

# Sort query params output of verified routes for robust url comparisons
config :phoenix,
  sort_verified_routes_query_params: true

# No mail leaves the tests: the adapter sends the message to the test process.
config :shelf_web, :mail_adapter, Swoosh.Adapters.Test

config :phoenix_test, :endpoint, ShelfWebWeb.Endpoint
