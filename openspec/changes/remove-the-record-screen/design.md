## Context

`derive-screens-from-declarations` added `LagrangeWeb.Screen` to
`lagrange_web_kit` and the `:screen` kind to `lagrange_test_kit_web`
(commits 759273af2, 9ce4b64b2, 0017de592, 39d40a1d8, 07f45305e). Nothing
outside those packages' tests uses either.

## Decisions

### D1. Delete, do not deprecate

No product calls the screen, so nothing needs a deprecation window. The
modules, the router macro, the nav component and their tests go in one
step.

### D2. The web kit drops `backpex` and `ash_backpex`

The web kit names Backpex only in the screen modules and in
`lagrange_screens/1`. The admin kit keeps its own pins; `mix.lock` keeps
both packages for it.

### D3. `LagrangeWeb.Format.decimal/2` goes with the screen

Only `LagrangeWeb.Screen.Decimal` calls it (`web-shell/FR-425`). The
admin kit's run page rounds with its own private `decimal/2`. The
format module's moduledoc returns to its dates.

### D4. The content security policy test keeps its router without screens

`web-shell/FR-434/S2` reads every route the test router mounts. The
router stops calling `lagrange_screens/1`, and the assertion that a
`/catalog` route exists goes with it; the routes of `lagrange_routes/1`
are still read. The open change's scenario text drops `lagrange_screens()`.

### D5. `lagrange_test_kit_web` stops depending on the web kit in test

The test dependency on `lagrange_web_kit` came with the `:screen` kind
(07f45305e) and serves only its fixture; the fixture's `PubSub`,
`ScreenEndpoint` and the `:lagrange_web_kit` endpoint setting go with it.

## Reuse record

Searched before deciding: `LagrangeAdminWeb.LiveResource`
(`lagrange_admin_kit`, also AshBackpex), `LagrangeGen.RecordPages`
(`lagrange_gen`), Axonn's `apps/axonn_admin`, Reelsberry, RESHER and
`examples/gatehouse_phoenix`. None uses the screen, so nothing is moved
or kept for a caller.

## Enforcement

`mix compile` of every package and product that named a deleted module
fails at the call; `package_surface` and `api.snapshot` fail on a public
name left listed; `mix openspec.check` reads the removed requirements'
scenario links.
