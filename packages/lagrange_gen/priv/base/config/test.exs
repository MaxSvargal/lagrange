import Config

config :my_app, MyAppWeb.Endpoint,
  http: [ip: {0, 0, 0, 0}, port: MY_APP_TEST_PORT],
  secret_key_base: String.duplicate("a", 64),
  server: false

config :phoenix_test, :endpoint, MyAppWeb.Endpoint

config :lagrange_app, test_kit: true

config :logger, level: :warning
