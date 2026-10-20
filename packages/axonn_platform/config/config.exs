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

  config :axonn, Axonn.Assets.Asset,
    project_resource: Axonn.Platform.Standalone.Project,
    project_table: "hosting_projects"

  config :swoosh, :api_client, false
end

if config_env() == :test do
  config :axonn, Axonn.Storage.Filesystem,
    root: Path.expand("../tmp/test-tenant-storage", __DIR__)
end

if config_env() == :test do
  config :logger, level: :warning
  config :bcrypt_elixir, log_rounds: 1

  config :axonn_resource,
    repo: Axonn.Platform.TestRepo,
    effects_outbox: Axonn.Effects.Outbox,
    effects_check: [
      external: [
        {Axonn.Storage.Objects, :put},
        {Axonn.Storage.Objects, :delete},
        {Axonn.Storage.Objects, :delete_prefix},
        {{:variable, :provider}, :change_plan},
        {{:variable, :provider}, :cancel},
        {{:variable, :provider}, :credit}
      ],
      after_commit: []
    ],
    tenant_source: Axonn.Tenancy,
    operator_access: [
      operator_check: Axonn.Operators.Checks.ActorIsOperator,
      step_up_check: Axonn.Operators.Checks.RecentSecondFactor,
      audit_change: Axonn.Operators.Changes.Audit,
      house_work_validation: Axonn.Operators.Validations.HouseWorkOnly,
      operator: Axonn.Operators.Operator
    ]

  config :axonn_resource, Axonn.Verification.Runtime, mode: :assert
  config :axonn_resource, test_isolation: Axonn.Platform.TestSupport.Isolation

  config :axonn, Axonn.Tenancy.Lifecycle,
    participants: [
      Axonn.Billing.TenantLifecycle,
      Axonn.Accounts.TenantLifecycle,
      Axonn.Metering.TenantLifecycle,
      Axonn.Storage.TenantLifecycle
    ]

  config :axonn, Axonn.Webhooks,
    catalogues: [Axonn.Platform.TestSupport.EventCatalogue],
    disable_after: 15,
    req_options: [plug: {Req.Test, Axonn.Webhooks.Delivery}, retry: false]

  config :axonn, Axonn.Webhooks.Inbound,
    sources: %{
      "stripe" => [module: Axonn.Billing.Providers.Stripe],
      "fake" => [module: Axonn.Billing.Providers.Fake]
    }

  config :axonn, Axonn.Metering.Bounds,
    deduplication_window_ms: 7 * 24 * 60 * 60 * 1_000,
    retention_ms: :indefinite

  config :axonn, Axonn.Metering.Changes.DeidentifyTenantRecords,
    key: "dev-only-metering-deidentification-key-not-for-production"

  config :axonn, Axonn.Mailer, adapter: Axonn.Mailer.CaptureAdapter

  config :axonn, Axonn.Mailer.UnisenderGo.Credential,
    key: "test-only-not-a-credential",
    endpoint: "https://go2.unisender.test/ru/transactional/api/v1"

  config :axonn, :confirmation_link_on_screen, true

  config :axonn, Axonn.Storage.Objects,
    endpoint: System.get_env("AXONN_OBJECTS_ENDPOINT") || "http://127.0.0.1:9002",
    bucket: System.get_env("AXONN_OBJECTS_BUCKET") || "axonn-test-assets",
    region: System.get_env("AXONN_OBJECTS_REGION") || "us-east-1",
    access_key_id: System.get_env("AXONN_OBJECTS_ACCESS_KEY_ID") || "GKaxonndev",
    secret_access_key: System.get_env("AXONN_OBJECTS_SECRET_ACCESS_KEY") || "axonndevsecretkey"

  config :axonn, product: Axonn.Platform.Test.FixtureProduct

  config :axonn,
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

  config :axonn, :tenant_content_domains, [Axonn.Platform.TestSupport.Notes]
  config :axonn, token_signing_secret: "KF0XqMgsOnsWhOqcva0dhtmwT+B9jcrT"
  config :axonn, identity_base_url: "http://localhost:4200"
  config :axonn, admin_base_url: "https://admin.axonn.test"
  config :axonn, identity_from: {"Axonn (test)", "noreply@axonn.test"}

  config :axonn_platform, Axonn.Platform.TestRepo,
    username: "axonn_app",
    password: System.get_env("AXONN_TEST_DB_PASSWORD", "app"),
    hostname:
      System.get_env("AXONN_TEST_DB_HOST") || System.get_env("AXONN_DB_HOST", "localhost"),
    port:
      String.to_integer(
        System.get_env("AXONN_TEST_DB_PORT") || System.get_env("AXONN_DB_PORT", "5432")
      ),
    database:
      System.get_env("AXONN_TEST_DB_NAME") ||
        "axonn_test#{System.get_env("MIX_TEST_PARTITION")}",
    pool: Ecto.Adapters.SQL.Sandbox,
    pool_size: {Axonn.TestKit.PoolSize, :size, []},
    ownership_timeout: :infinity,
    queue_target: 5_000,
    queue_interval: 10_000
end
