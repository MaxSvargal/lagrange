## Why

A record page has three implementations. `LagrangeWeb.Screen`
(`packages/lagrange_web_kit/lib/lagrange_web/screen.ex`, `web-shell/FR-429`)
declares a page over a resource on AshBackpex in a few lines.
`LagrangeAdminWeb.LiveResource`
(`packages/lagrange_admin_kit/lib/lagrange_admin_web/live_resource.ex`,
87 lines) is the same AshBackpex base with create, edit and delete
refused. `LagrangeGen.RecordPages`
(`packages/lagrange_gen/lib/lagrange_gen/record_pages.ex`, 1,116 lines,
of a 10,534-line generator) writes hundreds of lines of LiveView per
entity into the product, which the product then owns and maintains
(MEASURED 2026-11-05).

`derive-screens-from-declarations` built the screen and says the
generator will emit screens "in a separate change once this one is
verified"; this is that change. One gap blocks it: a screen over a
tenant-scoped resource does not compile, because the adapter passes no
tenant (`screen.ex`, moduledoc). Almost every product resource is
tenant-scoped. RESHER, the next product, has 24 hand-written LiveViews
holding 15k of its 24k web lines; Lagrange's own admin kit has 26
LiveView files.

## What Changes

- **A screen works over a tenant-scoped resource.** The screen reads and
  writes in the signed-in organization's tenant.
- **The generator emits screens.** `lagrange_gen.gen.entity` and
  `gen.page` write a `use LagrangeWeb.Screen` module per entity instead
  of record page code; `LagrangeGen.RecordPages` and its templates go.
- **The admin base is a screen.** `LagrangeAdminWeb.LiveResource` becomes
  `use LagrangeWeb.Screen, refuse: [:new, :edit, :delete]` plus the
  admin's step-up and `offer?/2`.

## Non-Goals

- Converting hand-written admin LiveViews that are not record pages
  (atlas, replay, prompt). They are studio pages.
- Converting a product's existing generated pages. The upgrader lists
  them; the product converts when it touches them.
- A screen DSL beyond AshBackpex's. Fields and actions stay AshBackpex's.

## Metric

- Record page implementations: 3 today; target 1.
- Generator `lib` lines: 10,534 today; target 9,500 or fewer.
- Generated lines per entity in a product: hundreds today; target 20 or
  fewer.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-430` and `web-shell/FR-419`.
- `admin-console`: adds `admin-console/FR-062`.

## Impact

- `packages/lagrange_web_kit/lib/lagrange_web/screen.ex` and its adapter.
- `packages/lagrange_gen`: entity and page generators; `boards/1`,
  `views/1` and `linked/2` move to `LagrangeGen.Screens`, then
  `record_pages.ex` and templates are deleted.
- `packages/lagrange_admin_kit/lib/lagrange_admin_web/live_resource.ex`,
  and with it every admin record page, the effect page
  (`effect_run_live.ex`) included, which `put-the-outbox-on-oban` leaves
  to this change.

## Consumers

- Reelsberry, Axonn: generated pages they hold keep working; new ones
  are screens. Cost: none forced. Escape hatch: `live_view:` on a
  screen draws a page of the product's own (`web-shell/FR-428`).
- RESHER: gains generated screens over tenant resources for its record
  pages when it moves. Cost: none now.
