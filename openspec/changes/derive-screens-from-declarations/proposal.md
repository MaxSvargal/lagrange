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

The pieces a declaration needs are in the framework: attribute formats
(`lagrange_web_kit/lib/lagrange_web/format.ex`), responsiveness tiers
(`lagrange_web_kit/lib/lagrange_web/interaction.ex:13-22`), optimistic
updates (`live_optimistic`), the shell's panes and its router call
(`web-shell/FR-402`, `FR-410`) and derived surface suites keyed per
declaration (`lagrange_test_kit_web/lib/lagrange/test_kit/surface/test.ex:4-10`).
What is missing is the declaration that ties them, and one LiveView that
draws it at run time instead of a generator that writes it once.

## What Changes

- **A screen declaration in `lagrange_web_kit`.** A web module (not the
  resource: the domain does not know the web) declares a screen over one
  resource: `key`, `title`, `area`, `path`; a `list` (columns, search,
  filters, sort, an optional tree); a `card` (sections of fields, tabs of
  related rows, custom blocks); and `actions` (Ash actions with an optional
  confirmation, and custom ones). Verifiers fail compilation on a field the
  resource lacks or may not read, an action it lacks or that has no policy,
  a duplicate key and an overlapping path.
- **One LiveView draws every declared screen.** Fields are drawn by
  attribute type through `LagrangeWeb.Format` and `AshPhoenix.Form`;
  required from `allow_nil?`; references through a picker. An action
  button carries `data-action`, is shown only when `Ash.can?` says the
  actor may run it, and is recorded at a responsiveness tier.
- **One router call and the shell's navigation** mount every screen's
  routes and menu entries from the declarations.
- **Three ways out, in order of weight:** a field's own component; a
  block of the card (a function or live component given the record and
  the actor's permissions); a screen's own LiveView. The way out keeps the
  route, the menu entry and the derived suite.
- **A derived surface suite per screen.** A new surface kind, `:screen`,
  derives one check per declared action: the button is found by its
  `data-action`, runs its action, and is absent for an actor whose policy
  refuses it.
- **`lagrange_gen` emits a declaration** for a record page instead of its
  LiveView code, in a separate change once this one is verified.

## Non-Goals

- Free layout. Sections, tabs and columns only; a screen that needs its
  own layout takes the third way out.
- Replacing the operator admin. `lagrange_admin_kit` stays on AshBackpex;
  only the word list (`page`, `section`) is shared with `ProductAdmin`.
- Product mechanisms in the card (history, attachments, custom fields,
  labels). They are a product's blocks until a second product needs them.
- Generating the screen's documentation. A product may derive its element
  table from the declaration; the platform does not.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `web-shell`: adds `web-shell/FR-417` (a screen declaration), `FR-413`
  (fields and columns by type), `FR-414` (actions by policy and tier),
  `FR-415` (routes and menu from declarations) and `FR-416` (three ways
  out).
- `testing`: adds `testing/FR-1013` (a derived surface suite per screen).

## Impact

`lagrange_web_kit` gains a Spark DSL, verifiers, one LiveView and a router
macro; `lagrange_test_kit_web` gains a surface kind. No existing page
changes. `lagrange_gen` moves to the declaration in a follow-up change and
then drops most of `record_pages.ex`.

## Consumers

- generated apps: `packages/lagrange_gen/lib/lagrange_gen/record_pages.ex` writes a record page per entity as code the app then keeps.
- RESHER: every reference and document list and card, 24 screens now and dozens planned, each 400-700 lines today.

Cost: one Spark extension, one LiveView, one router macro, one surface kind.
Escape hatch: a screen's own LiveView (the third way out), or no declaration at all.
