# AxonnTestKitWeb

The web test kits of an Axonn product (`testing/FR-036`), compiled under the
test env only:

- `AxonnWeb.Journey`: a person's path through a page as `given`, `actor` and
  steps, each journey one test; `smoke: true` runs it in a browser.
- `AxonnWeb.Surface.Test`: one suite per generic renderer, derived from the
  declarations it draws.
- `AxonnWeb.Surface.Test.Untranslated.english/2`: the English text runs left
  in a page rendered in another locale.
- `Axonn.Examples.Routes`: a signed-out visit to every live route.

Depend on it from the app's web layer for tests only:

```elixir
{:axonn_test_kit_web, path: "../../packages/axonn_test_kit_web", env: Mix.env(), only: :test}
```

## Configuration

The kits read what they need of the app from its test config:

```elixir
config :axonn_test_kit_web, AxonnWeb.Journey,
  endpoint: MyAppWeb.Endpoint,
  case: MyAppWeb.ConnCase,
  browser_case: MyAppWeb.BrowserCase,
  gate_pane: MyAppWeb.GatePane,
  gate_path: "/workspace/test/gates",
  root: Path.expand("../apps/my_app_web", __DIR__)

config :axonn_test_kit_web, AxonnWeb.Surface.Test,
  case: MyAppWeb.ConnCase,
  gettext: MyAppWeb.Gettext,
  renderers: [%{kind: :gate_ask, renderer: MyAppWeb.Gate, function: :gate, ...}]
```

A `use` may pass any journey option itself. A journey module whose
`endpoint:` or case module is missing does not compile, and the error names
the option. The tenant a journey or a surface check parks its run in comes
from the engine kit's glue (`config :axonn_engine, Axonn.Engine.Test, glue:`).
