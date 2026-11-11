import Config

import_config "../../lagrange_engine/config/config.exs"

if config_env() == :test and Mix.Project.config()[:app] == :lagrange_test_kit_web do
  config :lagrange_kernel, product: Lagrange.TestKitWeb.Fixture.Product
  config :lagrange_engine, Lagrange.Engine, pipelines: Lagrange.TestKitWeb.Fixture.Pipelines

  config :lagrange_test_kit_web, Lagrange.TestKitWeb.Fixture.Endpoint,
    secret_key_base: String.duplicate("fixture", 10),
    live_view: [signing_salt: "fixture-live"],
    render_errors: [formats: [html: Lagrange.TestKitWeb.Fixture.ErrorHTML], layout: false],
    server: false

  config :phoenix, :json_library, Jason

  config :lagrange_engine, Lagrange.Examples, generators: Lagrange.Platform.TestSupport.Generators

  config :lagrange_test_kit_web, LagrangeWeb.Journey,
    endpoint: Lagrange.TestKitWeb.Fixture.Endpoint,
    case: Lagrange.TestKitWeb.Fixture.ConnCase,
    gate_pane: Lagrange.TestKitWeb.Fixture.GatePane,
    root: Path.expand("..", __DIR__)

  config :lagrange_test_kit_web, LagrangeWeb.Surface.Test,
    case: Lagrange.TestKitWeb.Fixture.ConnCase,
    gettext: Lagrange.TestKitWeb.Fixture.Gettext,
    renderers: [
      %{
        kind: :gate_ask,
        renderer: Lagrange.TestKitWeb.Fixture.Gate,
        function: :gate,
        suite: Lagrange.TestKitWeb.Fixture.GateAskTest,
        file: "test/fixture/gate_ask_test.exs",
        reason: nil
      }
    ]
end
