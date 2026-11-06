## Context

See proposal.md, Why. Three shapes exist: generated page code
(`lagrange_gen`), AshBackpex pages for operators (`lagrange_admin_kit`),
and hand-written product LiveViews. The framework already owns the parts
a screen composes: AshBackpex, `LagrangeWeb.Format`, the shell's panes
and router call, and the surface suite registry.

## Goals / Non-Goals

Goal: a product reference screen is a 30-60 line AshBackpex module and
one test line; the platform's generator writes screen modules, not pages. Non-goals:
see the proposal.

## Decisions

### D1. AshBackpex is the screen, Lagrange adds a base module

A product screen is `use LagrangeWeb.Screen`, which is
`AshBackpex.LiveResource` plus the product's actor and the screen's
`key`, `area` and `path`. AshBackpex already derives fields by type,
fails compilation on a field the resource lacks
(`deps/ash_backpex/lib/ash_backpex/live_resource/transformers/generate_backpex.ex:74-80`),
authorizes CRUD and item actions per record and limits pickers to
authorized rows. The admin kit's base refuses `:new`, `:edit` and
`:delete` (`lagrange_admin_kit/lib/lagrange_admin_web/live_resource.ex:20`)
because operators write only through named item actions; that is
Lagrange's rule, not AshBackpex's, so the product base leaves it out.
Alternatives: a Lagrange screen DSL and one drawing LiveView (cut by the
owner's simplification review, 2026-11-05: it rebuilds what AshBackpex
draws); generated page code (`lagrange_gen`, rejected: generated pages
drift).

### D2. The base lives in `lagrange_web_kit`

Product screens are tenant pages in the product's shell, not operator
pages, so the base sits beside the shell in `lagrange_web_kit`, which
gains `backpex` and `ash_backpex` at the pins the admin kit already holds
(`lagrange_admin_kit/mix.exs:76-77`). Alternative: the admin kit, rejected
because a product would pull the operator console to draw a tenant page.

### D3. Decimals through `LagrangeWeb.Format`

`LagrangeWeb.Format` has only `date/1` and `moment/1`. The change adds
`decimal/2` for money and quantities in the reader's locale, the Gettext
locale `LagrangeWeb.Live.LocaleHook` sets, and the base maps
`Ash.Type.Decimal` to a Backpex field that calls it, through AshBackpex's
`field_type_mappings`. The scenarios' fixture resources use
`Ash.DataLayer.Ets` with policies, so the web kit's tests need no repo.

### D4. The surface suite is a new kind, not a new kit

A screen is one more renderer with declarations in
`LagrangeWeb.Surface.Test`, so its checks are keyed and counted the way
gate and refusal checks are (`verification/FR-029`). It presses Backpex's
`phx-value-action-key` control.

### D5. The router finds screens by their source, not by a list

`web-shell/FR-427/S1` forbids a second edit, and `web-shell/FR-429/S2`
needs a compile error naming both screens. The existing
`LagrangeWeb.Shell.Router.lagrange_routes/1` mounts product extensions it
reads from `Lagrange.Product.Info.extensions/1`, a list the product keeps.
A new macro, `lagrange_screens/1`, instead finds every module under the
router project's `elixirc_paths` whose source calls
`use LagrangeWeb.Screen`, compiles each with `Code.ensure_compiled!/1`,
records the files as `@external_resource` and answers
`__mix_recompile__?/0` true when the set of screen files changes. It checks
keys and paths across all screens before mounting each with
`Backpex.Router.live_resources/3`, or its own `live_view`. A test passes
`paths:` to point it at fixture sources.

Alternatives: a list of screens in the product declaration (rejected: a
new screen is then two edits); one catch-all route that looks the screen
up at run time (rejected: an overlap cannot fail compilation and `~p`
cannot verify a screen path).

### D6. Navigation from the router's list

The shell has no area list today. The header's `views` slot holds view
tabs, and `LagrangeWeb.Shell.UI.SideNav` already draws a two-level list
with one current entry. The navigation component renders one
`side_nav_group` per `area` and one `side_nav_item` per screen title, fed
by the list `lagrange_screens/1` compiled, so the routes and the menu
cannot disagree.

## Decided while building

Choices the implementation made where the plan was silent or could not
be followed as written (2026-11-05):

- **D3's fixtures are on Postgres, not `Ash.DataLayer.Ets`.** AshBackpex
  reads the repo from `<data layer>.Info.repo/1` and requires it, and
  Backpex's reference field reads the picker's rows through an Ecto repo
  and the resource's Ecto association, so an Ets resource cannot back a
  screen. The web kit's tests seed `screen_units` and `screen_items`
  through `Lagrange.Platform.TestRepo`, from a migration under
  `test/support/migrations`.
- **Decimals are mapped by the screen's own transformer**, not by
  `field_type_mappings`: AshBackpex reads that from application
  config, which a framework package may not set for a product. A
  `LagrangeWeb.Screen.Dsl` transformer, run before AshBackpex derives the
  page, gives a `Ash.Type.Decimal` field with no `module` the field
  `LagrangeWeb.Screen.Decimal`.
- **A misspelt field fails in the same transformer**, so the error names
  the screen; AshBackpex's own error names only the resource.
- **The picker is limited to readable rows on every reference.**
  AshBackpex limits it only when the relationship has a filter or a sort;
  the transformer sets `options_query` to `LagrangeWeb.Screen.Picker`,
  which runs AshBackpex's own authorized query, on every reference field
  that sets none.
- **An item action is a module from `LagrangeWeb.Screen.Action`**, keyed
  by the Ash action it runs, because AshBackpex's `can?/3` asks
  `Ash.can?` by the item action's key; a key that differs from the
  action fails compilation.
- **A screen over a tenant-scoped resource does not compile.** The
  AshBackpex adapter sends the actor and no tenant, and its adapter is
  fixed by AshBackpex's generated `use Backpex.LiveResource`, so a screen
  cannot pass the tenant without a fork. The screen's transformer raises,
  naming the screen and the reason, instead of letting it run with none.
- **A product configures Backpex itself**: `config :backpex` with its
  `pubsub_server` and translators, as the admin kit does; the web kit
  sets them only for its tests.
- **`LagrangeWeb.Format.decimal/2` is `@doc false` for now.** The surface
  gate refuses a documented function only its own package calls; it is
  documented when a caller outside the web kit appears.
- **Each screen's routes are named by its `key`** (`as:`), because
  Phoenix cannot infer a route name from a module without a `Live`
  suffix.
- **The router finds screens by reading source**, not by loaded modules:
  `lagrange_screens/1` parses each `.ex` file under the project's
  `elixirc_paths` (or its `paths:` option) for a `defmodule` whose body
  calls `use LagrangeWeb.Screen`, then compiles those modules. A clash
  of keys or paths is a `CompileError` at the router call, naming both
  modules. Two paths clash when one is a segment-wise prefix of the
  other, a `:param` segment matching any segment.
- **A navigation entry is a plain link** (`href`), because each screen
  is its own Backpex live session; the entry at or above the current
  path is the current one.
- **The `:screen` suite takes its record and actors from the product.**
  A generic suite cannot know who a policy allows, so the `:screen`
  entry names a `fixture: {module, function}` that seeds a record and
  returns it with an allowed and a refused actor, beside the router
  (`renderer`, `function: :__screens__`) and the `endpoint`. The check
  opens the record's card, presses the control by its action key,
  confirms when Backpex asks, and reads "the action ran" as "the record,
  reloaded, changed". The suite's tests are keyed `surface:screen:`,
  not by the renderer module, as the spec asks.
- **Delete runs as the actor.** AshBackpex's `delete_all/2` destroys
  with `authorize?: false`, because Backpex gives the adapter no assigns.
  Every screen's `:delete` item action is `LagrangeWeb.Screen.Delete`
  instead, which destroys each record through the resource's destroy
  action as the signed-in actor with `authorize?: true`; a screen that
  strips or declares its own `:delete` keeps its choice.
- **A `:screen` entry is required only of an app with a screen.**
  `completeness/2` asks for it when a module of the app answers
  `__screen__/0`, so a product with no screen is not told to register
  one. The check runs the refused actor first, then presses as the
  allowed one; a removed record counts as the action having run, so
  each screen's delete is checked too.
- **The kit's fixture screen policies name actions, not action types**,
  so `archive` (an update) is decided by its own policy alone.

## Reuse record

- `AshBackpex.LiveResource` and Backpex: reused as the screen (D1).
- `LagrangeAdminWeb.LiveResource`: examined; its refused list is the one
  rule a product screen must not have, so the product base is its own
  module (D1).
- `LagrangeGen.RecordPages`: what a follow-up change replaces with screen
  modules.
- `LagrangeWeb.Format`: reused, gains `decimal/2` (D3).
- `LagrangeWeb.Shell.UI.SideNav`: reused for the navigation (D6).
- `LagrangeWeb.Shell.Router.lagrange_routes/1`: examined; its extension
  list is a product edit, so screens get their own macro (D5).
- `LagrangeWeb.Surface.Test` (`lagrange_test_kit_web`, compiled in test
  only): reused, `:screen` added to its seven kinds.

## Risks / Trade-offs

- [Backpex's look is not the shell's] -> the product passes its layout;
  a screen that needs more takes its own LiveView, and a product counts
  those and reviews the number.
- [Performance of a generic list on large tables] -> Backpex paginates
  through the AshBackpex adapter; measured before approval.

## Deferred

By the owner's simplification review (2026-11-05):

- **The screen DSL and the drawing LiveView** (old D1-D4, D9). AshBackpex
  covers them. Build a DSL of Lagrange's own only if a product's screens
  need what Backpex cannot draw and more than a third of them take their
  own LiveView.
- **Recording each action at a responsiveness tier** of
  `LagrangeWeb.Interaction`. Backpex item actions confirm or run; build
  the tier record when a product names an optimistic action on a screen.
- **Screens over tenant-scoped resources.** Build when a product needs
  one: an adapter (or an upstream AshBackpex option) that passes the
  tenant from the signed-in member's organization on every read and
  write, with a test that a person of one organization never sees
  another's rows; then drop the compile refusal.
- **A card block given the record and the permissions** (the middle way
  out). A screen's own LiveView covers it until a second product asks.

## Open Questions

- Should `ProductAdmin` pages become screens, so operators and products
  share one base, or stay apart?
- Does a document frame (lines, totals, "create from") belong on a screen,
  or stay a product's own LiveView until a second product posts documents?
