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
