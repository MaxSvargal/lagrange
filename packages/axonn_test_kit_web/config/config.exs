import Config

import_config "../../axonn_engine/config/config.exs"

if config_env() == :test and Mix.Project.config()[:app] == :axonn_test_kit_web do
  config :axonn_engine, Axonn.Engine, pipelines: Axonn.TestKitWeb.Fixture.Pipelines

  config :axonn_test_kit_web, Axonn.TestKitWeb.Fixture.Endpoint,
    secret_key_base: String.duplicate("fixture", 10),
    live_view: [signing_salt: "fixture-live"],
    render_errors: [formats: [html: Axonn.TestKitWeb.Fixture.ErrorHTML], layout: false],
    server: false

  config :phoenix, :json_library, Jason

  config :axonn_engine, Axonn.Examples, generators: Axonn.Platform.TestSupport.Generators

  config :axonn_test_kit_web, AxonnWeb.Journey,
    endpoint: Axonn.TestKitWeb.Fixture.Endpoint,
    case: Axonn.TestKitWeb.Fixture.ConnCase,
    gate_pane: Axonn.TestKitWeb.Fixture.GatePane,
    root: Path.expand("..", __DIR__)

  config :axonn_test_kit_web, AxonnWeb.Surface.Test,
    case: Axonn.TestKitWeb.Fixture.ConnCase,
    gettext: Axonn.TestKitWeb.Fixture.Gettext,
    renderers: [
      %{
        kind: :gate_ask,
        renderer: Axonn.TestKitWeb.Fixture.Gate,
        function: :gate,
        suite: Axonn.TestKitWeb.Fixture.GateAskTest,
        file: "test/fixture/gate_ask_test.exs",
        reason: nil
      }
    ]
end
