import Config

config :ash, default_string_length_count: :codepoints
config :ash_oban, pro?: false, actor_persister: Lagrange.Accounts.ActorPersister

config :lagrange_kernel, repo: Lagrange.Platform.TestRepo

if config_env() in [:dev, :test], do: config(:swoosh, :api_client, false)

if config_env() == :test do
  config :logger, level: :warning
  config :bcrypt_elixir, log_rounds: 1

  config :lagrange_resource,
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
    ]

  config :lagrange_resource, Lagrange.Verification.Runtime, mode: :assert

  config :lagrange_resource, Lagrange.Resource.Secrets,
    key: "BwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwcHBwc="

  config :lagrange_resource, test_isolation: Lagrange.Platform.TestSupport.Isolation

  config :lagrange_kernel, Lagrange.Webhooks,
    catalogues: [Lagrange.Platform.TestSupport.EventCatalogue],
    disable_after: 15,
    req_options: [plug: {Req.Test, Lagrange.Webhooks.Delivery}, retry: false]

  config :lagrange_kernel, Lagrange.Integrations,
    req_options: [plug: {Req.Test, Lagrange.Integrations}, retry: false]

  config :lagrange_kernel, Lagrange.Metering.Bounds,
    deduplication_window_ms: 7 * 24 * 60 * 60 * 1_000,
    retention_ms: :indefinite

  config :lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
    key: "dev-only-metering-deidentification-key-not-for-production"

  config :lagrange_kernel, Lagrange.Mailer, adapter: Lagrange.Mailer.CaptureAdapter

  config :lagrange_kernel, Lagrange.Mailer.UnisenderGo.Credential,
    key: "test-only-not-a-credential",
    endpoint: "https://go2.unisender.test/ru/transactional/api/v1"

  config :lagrange_kernel, :confirmation_link_on_screen, true

  config :lagrange_kernel, product: Lagrange.Platform.Test.FixtureProduct

  config :lagrange_kernel, :tenant_content_domains, [Lagrange.Platform.TestSupport.Notes]
  config :lagrange_kernel, token_signing_secret: "KF0XqMgsOnsWhOqcva0dhtmwT+B9jcrT"
  config :lagrange_kernel, identity_base_url: "http://localhost:4200"
  config :lagrange_kernel, admin_base_url: "https://admin.lagrange.test"
  config :lagrange_kernel, identity_from: {"Lagrange (test)", "noreply@lagrange.test"}
end

# The kernel's own suite data (`testing/FR-1636`); a package that imports this file keeps its own.
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_kernel,
  do: import_config("test.exs")
