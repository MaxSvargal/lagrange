# lagrange_test_kit_web usage rules

The web test kits of a Lagrange product, compiled under the test env only.

- Depend on it from the web layer with `env: Mix.env(), only: :test`.
- Write a person's path through a page as a `LagrangeWeb.Journey` in
  `test/<app>_web/journeys/`: `given`, `actor`, then `visit`, `fill`, `press`,
  `answer` and `expect`, one journey per test, keyed
  `journey:<module>/<name>`; a failure names the step. `actor role` signs every
  later visit in through `sign_in_as:`; with no `actor` a journey visits signed out.
  `press` takes a gate action, a CSS selector or `text: "End session"` (the one button that
  reads it) and submits the form that holds it with `fill`'s values; `expect shows:` and
  `hides:` take `text:` too. `lint/1` refuses a
  `press` no reachable gate declares. Do not hand-roll a LiveView walk the
  journey can express.
- `smoke: true` runs a journey in a browser (`:playwright`), under the app's
  `smoke.ceiling`; a smoke journey holds a `needs: :browser` step.
- An `act` runs in a browser; end it with `needs: :live` and it runs against
  the LiveView, no browser session opened. Every other step is `:live`. Name
  the client hooks an act drives with `hooks: [...]`; a registered hook no
  browser act names is listed in the app's `test/journey_hooks.uncovered`,
  which only shrinks (a product's `precommit` step `journey_acts`).
- A journey waits in the page: the product's `BrowserCase.await_page/4` for
  the top page, a frame probe inside a frame, or an event. `Eventually` and
  monotonic-deadline loops in a journey file or the support it requires are
  refused (`journey_waits` source rule); the files it still allows only
  shrink.
- Check a generic renderer with `LagrangeWeb.Surface.Test`, which derives one
  suite from the declarations it draws.
- Find English left in a translated page with
  `LagrangeWeb.Surface.Test.Untranslated.english/2`.
- `Lagrange.Examples.Routes` visits every live route signed out and mounts every
  guarded one signed in through `sign_in_as: {Module, :function}`, named once in
  `config :lagrange_test_kit_web, sign_in_as:`: called with the conn and the role, it
  answers `{conn, tenant}`. With only `sign_in:` named, that function is called with the conn
  and the role. While both are unset each signed-in example carries
  `@tag signed_in: role` for the product's case. A signed-in visit passes on 200 or on a
  redirect to a path in `admitted:`; `only:` and `except:` take paths or `live_session`
  names, and `__lagrange_underivable__/0` lists what they leave out. `records: [id:
  {Module, :function}]` names what makes a record in a given tenant and answers its id: a
  guarded route with that path parameter is then mounted on a record of the signed-in tenant
  and must answer not found for another tenant's.
- `roles: [kinds]` with `sign_in_as:` visits every derived route once per kind, the kind
  passed as the role (`verification/FR-1590`). The access matrix file (`matrix:`, default
  `test/access.matrix`) pins each as `route:/path  kind  -  allow|refuse`; a refused kind must
  be redirected to a path in `refused:` or answered 403 or 404, and a route with no row for a
  kind fails. `MIX_ENV=test mix lagrange.examples.write` writes the rows; one that turns from
  `refuse` to `allow` needs `--change <id>`.
- Sign a member in for a LiveView test with
  `Lagrange.TestKit.SignIn.sign_in/3`, or mount at once with
  `Lagrange.TestKit.SignIn.live_as/4` (`require` it first): the conn's
  session holds the member's token and tenant as a completed sign-in leaves
  them. Pass `tenant:` when the member belongs to several tenants; a member
  with none fails before any request. Do not post the sign-in form from a
  LiveView test. A product with its own sign-in names it once in
  `config :lagrange_test_kit_web, sign_in: {Module, :function}` (or passes
  `sign_in:` to the call); the helper then calls `function.(conn, member)`.
  `sign_in: :platform` picks the platform accounts' session, which needs
  `lagrange_web_kit` in the product's deps.
- Configure the kits in the app's test config under
  `config :lagrange_test_kit_web, LagrangeWeb.Journey` and
  `LagrangeWeb.Surface.Test`; a missing endpoint or case fails at compile
  time, naming the option.
- The rules of `lagrange_test_kit` apply: every test `async: true`, no
  `put_env`, no sleeps.
- `use LagrangeWeb.ScreenActions, route:, control:, map:` checks a screen's controls against
  their actions for every actor kind of the product module (`verification/FR-1237`).
