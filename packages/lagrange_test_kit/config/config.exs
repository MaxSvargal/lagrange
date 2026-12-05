import Config

config :ash, default_string_length_count: :codepoints

if config_env() == :test do
  config :lagrange_test_kit, KitTest.Repo,
    url:
      System.get_env("DATABASE_URL", "ecto://postgres:postgres@localhost:5432/lagrange_test_kit"),
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 10

  config :lagrange_test_kit, KitTest.Endpoint,
    secret_key_base: String.duplicate("k", 64),
    server: false

  config :lagrange_test_kit, LagrangeTestKit,
    repos: [KitTest.Repo],
    migrations: [],
    after: &KitTest.Setup.run/0,
    sandbox: :manual

  config :lagrange_test_kit, greeting: "hello", ports: [mailer: KitTest.Mailer]
  config :phoenix, :json_library, Jason
  config :logger, level: :warning
end
