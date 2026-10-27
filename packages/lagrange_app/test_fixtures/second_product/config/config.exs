import Config

config :ash, default_string_length_count: :codepoints
config :second_product, ecto_repos: [SecondProduct.Repo]
config :second_product, greeting: "hello"
config :second_product, :ports, mailer: SecondProduct.Mailer.Smtp

config :second_product, SecondProduct.Endpoint,
  secret_key_base: String.duplicate("s", 64),
  server: false

config :phoenix, :json_library, Jason
config :logger, level: :warning

if config_env() == :test do
  config :lagrange_app, test_kit: true
  config :lagrange_test_kit, ports: [mailer: SecondProduct.Mailer]

  config :second_product, SecondProduct.Repo,
    url: System.get_env("DATABASE_URL", "ecto://postgres:postgres@localhost:5432/second_product"),
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: 10
end
