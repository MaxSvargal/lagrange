import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

config :axonn_platform,
  ash_domains: [
    Axonn.Accounts,
    Axonn.Tenancy,
    Axonn.Metering,
    Axonn.Assets,
    Axonn.Operators,
    Axonn.Billing,
    Axonn.Verification,
    Axonn.Effects,
    Axonn.Webhooks
  ]

if config_env() in [:dev, :test] do
  config :axonn, Axonn.Tenancy.Tenant,
    member_resource: Axonn.Accounts.Membership,
    period_platform_tokens: Axonn.Billing.Calculations.PeriodPlatformTokens

  config :axonn, Axonn.Assets.Asset, project_resource: Axonn.Platform.Standalone.Project

  config :swoosh, :api_client, false
end

if config_env() == :test do
  config :axonn, Axonn.Storage.Filesystem,
    root: Path.expand("../tmp/test-tenant-storage", __DIR__)
end

if config_env() == :test do
  config :axonn_resource, repo: Axonn.Platform.TestRepo

  config :axonn_platform, Axonn.Platform.TestRepo,
    username: "axonn_app",
    password: System.get_env("AXONN_TEST_DB_PASSWORD", "app"),
    hostname:
      System.get_env("AXONN_TEST_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost"),
    port:
      String.to_integer(
        System.get_env("AXONN_TEST_DB_PORT") || System.get_env("AXONN_DB_PORT", "5434")
      ),
    database: "axonn_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: System.schedulers_online() * 2,
    ownership_timeout: :infinity,
    queue_target: 5_000,
    queue_interval: 10_000
end
