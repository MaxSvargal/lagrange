import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false

kernel_domains = [
  Lagrange.Accounts,
  Lagrange.Tenancy,
  Lagrange.Metering,
  Lagrange.Operators,
  Lagrange.Verification,
  Lagrange.Outbox,
  Lagrange.Webhooks
]

config :lagrange_kernel, ash_domains: kernel_domains
config :lagrange_platform, ash_domains: kernel_domains

config :lagrange_platform, Lagrange.Tenancy.Tenant,
  member_resource: Lagrange.Accounts.Membership,
  period_platform_tokens: Lagrange.Metering.Calculations.PeriodPlatformTokens

config :lagrange_resource, repo: Lagrange.Platform.TestRepo

if config_env() in [:dev, :test], do: config(:swoosh, :api_client, false)

if config_env() == :test do
  config :logger, level: :warning
  config :bcrypt_elixir, log_rounds: 1

  config :lagrange_resource,
    effects_outbox: Lagrange.Outbox,
    effects_check: [
      external: [
        {Lagrange.Storage.Objects, :put},
        {Lagrange.Storage.Objects, :delete},
        {Lagrange.Storage.Objects, :delete_prefix},
        {{:variable, :provider}, :change_plan},
        {{:variable, :provider}, :cancel},
        {{:variable, :provider}, :credit}
      ],
      after_commit: []
    ],
    tenant_source: Lagrange.Tenancy,
    operator_access: [
      operator_check: Lagrange.Operators.Checks.ActorIsOperator,
      step_up_check: Lagrange.Operators.Checks.RecentSecondFactor,
      audit_change: Lagrange.Operators.Changes.Audit,
      house_work_validation: Lagrange.Operators.Validations.HouseWorkOnly,
      operator: Lagrange.Operators.Operator
    ]

  config :lagrange_resource, Lagrange.Verification.Runtime, mode: :assert
  config :lagrange_resource, test_isolation: Lagrange.Platform.TestSupport.Isolation

  config :lagrange_platform, Lagrange.Tenancy.Lifecycle,
    participants: [Lagrange.Accounts.TenantLifecycle, Lagrange.Metering.TenantLifecycle]

  config :lagrange_platform, Lagrange.Webhooks,
    catalogues: [Lagrange.Platform.TestSupport.EventCatalogue],
    disable_after: 15,
    req_options: [plug: {Req.Test, Lagrange.Webhooks.Delivery}, retry: false]

  config :lagrange_platform, Lagrange.Metering.Bounds,
    deduplication_window_ms: 7 * 24 * 60 * 60 * 1_000,
    retention_ms: :indefinite

  config :lagrange_platform, Lagrange.Metering.Changes.DeidentifyTenantRecords,
    key: "dev-only-metering-deidentification-key-not-for-production"

  config :lagrange_platform, Lagrange.Mailer, adapter: Lagrange.Mailer.CaptureAdapter

  config :lagrange_platform, Lagrange.Mailer.UnisenderGo.Credential,
    key: "test-only-not-a-credential",
    endpoint: "https://go2.unisender.test/ru/transactional/api/v1"

  config :lagrange_platform, :confirmation_link_on_screen, true

  config :lagrange_platform, product: Lagrange.Platform.Test.FixtureProduct

  config :lagrange_platform, :tenant_content_domains, [Lagrange.Platform.TestSupport.Notes]
  config :lagrange_platform, token_signing_secret: "KF0XqMgsOnsWhOqcva0dhtmwT+B9jcrT"
  config :lagrange_platform, identity_base_url: "http://localhost:4200"
  config :lagrange_platform, admin_base_url: "https://admin.axonn.test"
  config :lagrange_platform, identity_from: {"Axonn (test)", "noreply@axonn.test"}

  config :lagrange_platform, Lagrange.Platform.TestRepo,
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
    pool_size: {Lagrange.TestKit.PoolSize, :size, []},
    ownership_timeout: :infinity,
    queue_target: 5_000,
    queue_interval: 10_000
end
