# LagrangeTestKitWeb

The web test kits of a Lagrange product (`testing/FR-036`), compiled under the
test env only:

- `LagrangeWeb.Journey`: a person's path through a page as `given`, `actor` and
  steps, each journey one test; `smoke: true` runs it in a browser.
- `LagrangeWeb.Surface.Test`: one suite per generic renderer, derived from the
  declarations it draws.
- `LagrangeWeb.Surface.Test.Untranslated.english/2`: the English text runs left
  in a page rendered in another locale.
- `Lagrange.Examples.Routes`: a signed-out visit and a signed-in mount of every live
  route.

Depend on it from the app's web layer for tests only:

```elixir
{:lagrange_test_kit_web, path: "../../packages/lagrange_test_kit_web", env: Mix.env(), only: :test}
```

## Configuration

The kits read what they need of the app from its test config:

```elixir
config :lagrange_test_kit_web, LagrangeWeb.Journey,
  endpoint: MyAppWeb.Endpoint,
  case: MyAppWeb.ConnCase,
  browser_case: MyAppWeb.BrowserCase,
  gate_pane: MyAppWeb.GatePane,
  gate_path: "/workspace/test/gates",
  root: Path.expand("../apps/my_app_web", __DIR__)

config :lagrange_test_kit_web, LagrangeWeb.Surface.Test,
  case: MyAppWeb.ConnCase,
  gettext: MyAppWeb.Gettext,
  renderers: [%{kind: :gate_ask, renderer: MyAppWeb.Gate, function: :gate, ...}]
```

A product that signs members in its own way names its function once, and
`Lagrange.TestKit.SignIn.sign_in/3` calls it with the conn and the member in place of the
platform accounts' session:

```elixir
config :lagrange_test_kit_web, sign_in: {MyAppWeb.TestSignIn, :sign_in}
```

`Lagrange.Examples.Routes` and a journey's `actor` sign in through one option, a function of
a conn and a role that answers `{conn, tenant}`, or the conn alone; a `use` may pass another. A\nproduct that names only `sign_in:` has it called with the role:

```elixir
config :lagrange_test_kit_web, sign_in_as: {MyAppWeb.TestSignIn, :sign_in_as}
```

A signed-in example passes on 200 or on a redirect the `use` lists in `admitted: [paths]`; `only:` and
`except:` take paths or `live_session` names. `records: [id: {MyAppWeb.Records, :order_id}]` names, for a path parameter, the function that
makes a record in a tenant and answers its id; the route is then mounted on the signed-in tenant's
record and must answer not found for another tenant's.

`roles: [:member, :cashier]` visits every route once per actor kind. Each route and kind has a
row in the access matrix, `route:/settings/users  cashier  -  refuse`; a refused kind passes on
a redirect the `use` lists in `refused: [paths]` or on 403 or 404, and a route with no row fails
until `mix lagrange.examples.write` writes one.

The platform accounts' sign-in compiles only in a product that depends on
`lagrange_web_kit`; without it, a `live_as/4` that would sign in that way fails
the compile naming the package. The kit brings in none of the platform
packages its own suite uses, and no dependency's `test/support`
(`testing/FR-1088`).

A `use` may pass any journey option itself. A journey module whose
`endpoint:` or case module is missing does not compile, and the error names
the option. The tenant a journey or a surface check parks its run in comes
from the engine kit's glue (`config :lagrange_engine, Lagrange.Engine.Test, glue:`).
