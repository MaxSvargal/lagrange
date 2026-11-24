import Config

import_config "../../../packages/lagrange_observability/config/config.exs"

config :phoenix, :json_library, Jason

config :lagrange_console, LagrangeConsoleWeb.Endpoint,
  render_errors: [formats: [html: LagrangeConsoleWeb.ErrorHTML], layout: false],
  adapter: Bandit.PhoenixAdapter,
  live_view: [signing_salt: "lagrange console live"]

config :lagrange_kernel, :operator_password_auth?, true

if config_env() == :test do
  config :logger, level: :warning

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
