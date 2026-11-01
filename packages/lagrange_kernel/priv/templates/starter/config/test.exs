import Config

config :logger, level: :warning
config :bcrypt_elixir, log_rounds: 1

config :my_app, start_platform?: false
config :lagrange_model_access, resume_interrupted_steps?: false

config :my_app, MyApp.Repo,
  username: System.get_env("LAGRANGE_TEST_DB_USER", "my_app_app"),
  password: System.get_env("LAGRANGE_TEST_DB_PASSWORD", "app"),
  hostname:
    System.get_env("LAGRANGE_TEST_DB_HOST") || System.get_env("LAGRANGE_DB_HOST", "localhost"),
  port: String.to_integer(System.get_env("LAGRANGE_TEST_DB_PORT") || "5432"),
  database: System.get_env("LAGRANGE_TEST_DB_NAME") || "my_app_test",
  pool: Ecto.Adapters.SQL.Sandbox,
  pool_size: 10

config :my_app, Oban, testing: :manual

config :lagrange_storage, Lagrange.Storage.Filesystem,
  root: Path.expand("../tmp/storage", __DIR__)

config :lagrange_kernel, Lagrange.Mailer, adapter: Lagrange.Mailer.CaptureAdapter
config :lagrange_kernel, token_signing_secret: "test-only-token-signing-secret-000"

config :lagrange_resource, Lagrange.Verification.Runtime, mode: :assert

config :lagrange_engine, Lagrange.Engine,
  harness: Lagrange.Engine.Harness.Fake,
  models: Lagrange.Engine.Models.Fake,
  store: Lagrange.Engine.Store.Fake,
  workspace: Lagrange.Engine.Workspace.Fake,
  tenants: Lagrange.Engine.Tenants.Fake,
  meter: Lagrange.Engine.Meter.Fake

config :lagrange_engine, Lagrange.Engine.Roles.Model, verify_at_boot?: false
config :lagrange_engine, Lagrange.Tracing, enabled: false
config :opentelemetry, traces_exporter: :none

config :swoosh, :api_client, false

config :lagrange_engine, Lagrange.Engine.StageRunner, await_ms: 1_000

config :lagrange_engine, Lagrange.Engine.Tenants.ActiveCache, ttl_ms: 0
config :lagrange_engine, Lagrange.Engine.Prompt.Versions, cache: false
config :lagrange_engine, Lagrange.Engine.Port.Fake, enabled: true
