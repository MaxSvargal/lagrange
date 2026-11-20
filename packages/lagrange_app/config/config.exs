import Config

if config_env() == :test do
  config :lagrange_app, test_kit: true

  config :lagrange_app, LagrangeApp.ProbeFixtureWeb.Endpoint,
    secret_key_base: String.duplicate("k", 64),
    server: false

  config :lagrange_app, LagrangeApp.ProbeDrawnWeb.Endpoint,
    secret_key_base: String.duplicate("k", 64),
    server: false

  config :lagrange_app, LagrangeApp.ProbeAccountsWeb.Endpoint,
    secret_key_base: String.duplicate("k", 64),
    server: false

  config :ash, default_string_length_count: :codepoints
  config :ash_oban, pro?: false
  config :logger, level: :warning
end
