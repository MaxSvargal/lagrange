# Changelog

## Unreleased

### Added

- `Lagrange.Examples.Routes` takes `roles:`, `refused:` and `matrix:`: every derived route is visited
  once per actor kind and must answer as its `route:/path  kind  -  allow|refuse` row in the access
  matrix says; a route with no row for a kind fails (`verification/FR-1590`).
- `Lagrange.Examples.Routes` signs its signed-in examples in through `sign_in_as:`, from the `use`
  or `config :lagrange_test_kit_web, sign_in_as:`, so a product's case handles no `signed_in:` tag
  (`verification/FR-060`).
- `Lagrange.TestKit.SignIn.sign_in/3` and `live_as/4` sign a member in for a
  LiveView test with the platform accounts' session; a member with no tenant
  fails naming the member, before any request (`testing/FR-1183`).
- A product that depends on the kit compiles it without `lagrange_kernel`,
  `lagrange_billing`, `lagrange_storage`, `lagrange_web_kit` or any
  dependency's `test/support`; the platform accounts' sign-in (`sign_in:
  :platform`, the default) needs `lagrange_web_kit` and its absence fails
  `live_as/4`'s compile naming it (`testing/FR-1088`).
- `Lagrange.Examples.Routes` takes `records: [param: {Module, :function}]` and then visits a route
  with that path parameter with a record of the signed-in tenant and one of another tenant, which
  must answer not found (`verification/FR-060`).
- A journey's `actor` signs its visits in through `sign_in_as:`, from the `use` or `config
  :lagrange_test_kit_web, sign_in_as:` (`verification/FR-034`).
- A journey's `press` takes a CSS selector or `text:` on any page and submits the form that holds the
  control with `fill`'s values; `expect shows:` and `hides:` take `text:` (`verification/FR-034`).
- With no `sign_in_as:` named, the product's `sign_in:` function signs the routes suite and journeys\n  in: it is called with the conn and the role (`testing/FR-1183`).\n\n### Breaking

- A smoke journey with no `actor` visits signed out: `given run:` alone no longer signs the browser in
  (`verification/FR-034`).
- A signed-in example of `Lagrange.Examples.Routes` fails on a redirect its `use` does not list in
  `admitted:`, and a `use` that derives no example does not compile. `only:` and `except:` take paths
  or `live_session` names (`verification/FR-060`).
- `lagrange_test_kit_web/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

### Fixed

- `LagrangeWeb.ScreenActions` counts the actions its own test, its screen and the tasks they start
  run; a write of another async test during a press no longer fails the screen
  (`verification/FR-1237`).
