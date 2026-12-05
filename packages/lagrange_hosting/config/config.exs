import Config

import_config "../../lagrange_model_access/config/config.exs"

if config_env() == :test do
  config :lagrange_app, test_kit: true
  config :lagrange_web_kit, endpoint: Lagrange.Hosting.Test.Endpoint
  config :phoenix, :json_library, Jason

  config :lagrange_hosting, Lagrange.Hosting.Test.Endpoint,
    render_errors: [formats: [json: Lagrange.Hosting.Test.ErrorJSON], layout: false]

  config :lagrange_hosting, Lagrange.Hosting.Web.ColdStart, hold_ms: 0

  config :lagrange_engine, Lagrange.Engine,
    pipelines: Lagrange.Engine.Test.FixtureProduct.Pipelines,
    pubsub: Lagrange.Platform.PubSub,
    store: Lagrange.Platform.Ports.Store,
    workspace: Lagrange.Platform.Ports.Workspace,
    tenants: Lagrange.Platform.Ports.Tenants,
    meter: Lagrange.Platform.Ports.Meter,
    resources: [consumption: Lagrange.Metering.ConsumptionRecord]
end

# The hosting package's own suite data (`testing/FR-1636`).
if config_env() == :test and Mix.Project.config()[:app] == :lagrange_hosting,
  do: import_config("test.exs")
