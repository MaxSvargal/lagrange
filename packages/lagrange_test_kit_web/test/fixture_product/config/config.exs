import Config

if config_env() == :test do
  config :fixture_product, FixtureProduct.Endpoint,
    secret_key_base: String.duplicate("fixture", 10),
    server: false

  config :lagrange_test_kit_web, LagrangeWeb.Journey, endpoint: FixtureProduct.Endpoint
end
