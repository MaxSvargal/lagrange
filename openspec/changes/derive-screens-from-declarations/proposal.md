## Why

A product page that lists the rows of a resource, opens one, edits it and
runs its actions is written three times in the framework already, each in
its own shape:

- `lagrange_gen` writes a record page per plan entity as generated code:
  its fields, its update and delete forms and its `has_many` rows
  (`packages/lagrange_gen/lib/lagrange_gen/record_pages.ex:1-8`, 1115
  lines of generator). Each generated page is then the app's code to keep.
- `lagrange_admin_kit` draws operator pages over AshBackpex
  (`lagrange_admin_kit/lib/lagrange_admin_web/live_resource.ex:7-20`) and
  declares product pages and sections in `ProductAdmin`
  (`lagrange_admin_kit/lib/lagrange_admin_web/product_admin/dsl.ex:7-75`).
- An accounting product (RESHER) has 24 hand-written LiveViews, 15 000 of
  its 24 000 web lines, and plans a reference screen of 400-700 lines for
  each of the dozens still to come. Every one repeats the columns, the
  search, the fields by attribute type, the reference pickers, the action
  buttons hidden by policy, the route and the menu entry, and a hand-kept
  table of the page's elements that its liveness test reads.

The pieces a screen needs are in the framework: AshBackpex already
derives fields by attribute type, authorizes each CRUD and item action
with `Ash.can?` and limits a reference picker to the rows the actor may
read (`deps/ash_backpex/lib/ash_backpex/live_resource.ex:200-213`,
`deps/ash_backpex/lib/ash_backpex/relationship_options.ex:36-80`). The
operator console runs on it with Lagrange's rules on top, and one of those
rules, the list of refused actions
(`lagrange_admin_kit/lib/lagrange_admin_web/live_resource.ex:20`), is
what keeps it off product pages. What is missing is a product base module
without that list, one router call that mounts the screens and their menu,
and a derived test per action.

## What Changes

- **A product base module, `LagrangeWeb.Screen`, in `lagrange_web_kit`.**
  It is `AshBackpex.LiveResource` with the actor from the product's
  session, a `key`, an `area` and a `path`, and no refused actions: create,
  edit and delete are offered whenever the policies allow them. Fields,
  item actions and pickers are AshBackpex's; money and quantities are drawn
  through `LagrangeWeb.Format.decimal/2`.
- **One router call and the shell's navigation** mount every screen's
  routes and menu entries from the screen modules.
- **Two ways out, in order of weight:** a field's own Backpex field module;
  a screen's own LiveView. The way out keeps the route, the menu entry and
  the derived suite.
- **A derived surface suite per screen.** A new surface kind, `:screen`,
  derives one check per item action: the control is found by its action
  key, runs its action, and is absent for an actor whose policy refuses it.
- **`lagrange_gen` emits a screen module** for a record page instead of
  its LiveView code, in a separate change once this one is verified.

## Non-Goals

- A screen DSL or a drawing LiveView of Lagrange's own. AshBackpex is the
  DSL and Backpex draws; the owner's simplification review (2026-11-05)
  cut the new ones.
- Free layout. A screen that needs its own layout takes the second way
  out.
- Changing the operator admin. `LagrangeAdminWeb.LiveResource` keeps its
  refused actions.
- Product mechanisms in the card (history, attachments, custom fields,
  labels). They are a product's own LiveView until a second product needs
  them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-417` (a screen over the product base),
  `FR-413` (fields and columns by type), `FR-414` (actions by policy),
  `FR-415` (routes and menu from the screen modules) and `FR-416` (two ways
  out).
- `testing`: adds `testing/FR-1013` (a derived surface suite per screen).

## Impact

`lagrange_web_kit` gains one base module, `Format.decimal/2`, a router
macro and the `backpex` and `ash_backpex` dependencies the admin kit
already pins; `lagrange_test_kit_web` gains a surface kind. No existing page
changes. `lagrange_gen` moves to screen modules in a follow-up change and
then drops most of `record_pages.ex`.

## Consumers

- generated apps: `packages/lagrange_gen/lib/lagrange_gen/record_pages.ex` writes a record page per entity as code the app then keeps.
- RESHER: every reference and document list and card, 24 screens now and dozens planned, each 400-700 lines today.

Cost: one base module, one router macro, one surface kind.
Escape hatch: a screen's own LiveView (the second way out), or no screen module at all.
