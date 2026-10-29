# lagrange_test_kit_web usage rules

The web test kits of a Lagrange product, compiled under the test env only.

- Depend on it from the web layer with `env: Mix.env(), only: :test`.
- Write a person's path through a page as a `LagrangeWeb.Journey`: `given`,
  `actor` and steps, one journey per test; `smoke: true` runs it in a
  browser. Do not hand-roll a LiveView walk the journey can express.
- Check a generic renderer with `LagrangeWeb.Surface.Test`, which derives one
  suite from the declarations it draws.
- Find English left in a translated page with
  `LagrangeWeb.Surface.Test.Untranslated.english/2`.
- `Lagrange.Examples.Routes` visits every live route signed out.
- Configure the kits in the app's test config under
  `config :lagrange_test_kit_web, LagrangeWeb.Journey` and
  `LagrangeWeb.Surface.Test`; a missing endpoint or case fails at compile
  time, naming the option.
- The rules of `lagrange_test_kit` apply: every test `async: true`, no
  `put_env`, no sleeps.
