import Config

import_config "../../../packages/lagrange_observability/config/config.exs"

config :phoenix, :json_library, Jason

config :lagrange_console, LagrangeConsoleWeb.Endpoint,
  render_errors: [formats: [html: LagrangeConsoleWeb.ErrorHTML], layout: false],
  adapter: Bandit.PhoenixAdapter,
  live_view: [signing_salt: "lagrange console live"]

config :lagrange_console, hide_lagrange: true

if config_env() == :test do
  config :logger, level: :warning
  config :lagrange_console, hide_lagrange: false

  config :lagrange_console, LagrangeConsoleWeb.Endpoint,
    url: [host: "console.lagrange.test", port: 443, scheme: "https"],
    secret_key_base: "console-test-secret-key-base-console-test-secret-key-base-console",
    server: false,
    pubsub_server: LagrangeConsole.TestPubSub

  config :lagrange_kernel, Lagrange.Platform, pubsub: LagrangeConsole.TestPubSub

  config :lagrange_engine, Lagrange.Engine,
    store: Lagrange.Platform.Ports.Store,
    workspace: Lagrange.Platform.Ports.Workspace,
    tenants: Lagrange.Platform.Ports.Tenants,
    meter: Lagrange.Platform.Ports.Meter,
    resources: [consumption: Lagrange.Metering.ConsumptionRecord],
    pipelines: Lagrange.Engine.Registry.Empty
end

config :lagrange_kernel, product: LagrangeConsole.Product

if config_env() != :test do
  config :lagrange_kernel, repo: LagrangeConsole.Repo
  config :lagrange_console, ecto_repos: [LagrangeConsole.Repo]
end

if config_env() == :dev do
  config :lagrange_console, LagrangeConsoleWeb.Endpoint,
    url: [host: "127.0.0.1", port: 4100, scheme: "http"],
    http: [ip: {127, 0, 0, 1}, port: 4100],
    secret_key_base: "console-dev-secret-key-base-console-dev-secret-key-base-console-dev",
    check_origin: false,
    pubsub_server: Lagrange.Platform.PubSub

  config :lagrange_console, LagrangeConsole.Repo,
    url: System.get_env("DATABASE_URL", "ecto://postgres:postgres@localhost/lagrange_console_dev")

  config :lagrange_kernel, token_signing_secret: "dev-only-token-signing-secret-0000"
  config :lagrange_kernel, identity_base_url: "http://127.0.0.1:4100"
  config :lagrange_kernel, identity_from: {"Lagrange Console (dev)", "noreply@localhost"}
  config :lagrange_kernel, Lagrange.Mailer, adapter: Swoosh.Adapters.Logger
  config :swoosh, :api_client, false
  config :opentelemetry, traces_exporter: :none

  config :lagrange_kernel, Lagrange.Metering.Changes.DeidentifyTenantRecords,
    key: "dev-only-metering-deidentification-key-not-for-production"
end

if config_env() == :prod do
  config :logger, level: :info
  config :opentelemetry, traces_exporter: :none
  config :swoosh, :api_client, Swoosh.ApiClient.Req
  config :lagrange_kernel, Lagrange.Mailer, adapter: Swoosh.Adapters.Logger
  config :lagrange_engine, Lagrange.Engine.Roles.Model, verify_at_boot?: false

  config :lagrange_engine, Lagrange.Engine,
    harness: Lagrange.ModelAccess.EngineHarness,
    models: Lagrange.ModelAccess.EngineModels
end
