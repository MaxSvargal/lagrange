import Config

config :my_app, MyApp.Repo,
  username: System.get_env("DATABASE_USER", "postgres"),
  password: System.get_env("DATABASE_PASSWORD", "postgres"),
  hostname: System.get_env("DATABASE_HOST", "localhost"),
  database: "my_app_dev",
  pool_size: 10

config :lagrange_engine, Lagrange.Engine,
  harness: Lagrange.Engine.Harness.Fake,
  models: Lagrange.Engine.Models.Fake,
  store: Lagrange.Engine.Store.Fake,
  workspace: Lagrange.Engine.Workspace.Fake,
  tenants: Lagrange.Engine.Tenants.Fake,
  meter: Lagrange.Engine.Meter.Fake

config :lagrange_engine, Lagrange.Engine.Roles.Model, verify_at_boot?: false

config :lagrange_storage, Lagrange.Storage.Filesystem,
  root: Path.expand("../tmp/storage", __DIR__)

config :lagrange_kernel, Lagrange.Mailer, adapter: Swoosh.Adapters.Local
config :lagrange_kernel, token_signing_secret: "dev-only-token-signing-secret-0000"
config :swoosh, :api_client, false
config :lagrange_kernel, identity_base_url: "http://localhost:4000"
config :lagrange_kernel, identity_from: {"MyApp (dev)", "noreply@localhost"}

config :lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
  key: "dev-only-metering-deidentification-key-not-for-production"
