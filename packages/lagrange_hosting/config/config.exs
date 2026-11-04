import Config

import_config "../../lagrange_model_access/config/config.exs"

if config_env() == :test do
  config :lagrange_app, test_kit: true

  config :lagrange_engine, Lagrange.Engine,
    pipelines: Lagrange.Engine.Test.FixtureProduct.Pipelines,
    pubsub: Lagrange.Platform.PubSub,
    store: Lagrange.Platform.Ports.Store,
    workspace: Lagrange.Platform.Ports.Workspace,
    tenants: Lagrange.Platform.Ports.Tenants,
    meter: Lagrange.Platform.Ports.Meter,
    resources: [consumption: Lagrange.Metering.ConsumptionRecord]
end
