## 1. Base module

- [x] 1.1 Add `LagrangeWeb.Screen` in `lagrange_web_kit` (`use LagrangeWeb.Screen, key: K, area: A, path: P`): `use AshBackpex.LiveResource` with the actor taken from the product's session, no refused actions, `Ash.Type.Decimal` mapped to a Backpex field drawn through a new `LagrangeWeb.Format.decimal/2` in the Gettext locale `LagrangeWeb.Live.LocaleHook` sets, and `key`, `area`, `path` and the optional `live_view` readable from the module; add `{:backpex, "~> 0.20.0"}` and `{:ash_backpex, "~> 0.2.0"}` at the admin kit's pins; verify `web-shell/FR-429/S1`, `web-shell/FR-425/S1` and `S2`; oracle: a base that keeps the admin kit's refused list hides S1's edit control for an actor whose policy allows it, and a reference field without `live_resource` shows S1's `unit_id` instead of the unit's title.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/screen.ex -- added a before_compile `can?/3` answering false for :delete, :edit and :new
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/fields_test.exs:16 -- "a reference column shows the unit's title as a link to the unit's card"
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/screen/dsl.ex -- never set options_query on a reference field
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/fields_test.exs:34 -- "the unit picker offers only the units the actor may read"
- [x] 1.2 Draw item actions through AshBackpex's `can?/3` per record, each running only its Ash action, with Backpex's confirmation where the screen asks for one; verify `web-shell/FR-426/S1`; oracle: checking `Ash.can?` against the resource instead of the record draws S1's `archive` for an actor whose policy refuses it on that record.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/screen.ex -- added a before_compile `can?/3` asking AshBackpex about an item action with no record
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/actions_test.exs:19 -- "the card draws no archive control for an actor the policy refuses on the record"

## 2. Mounting

- [x] 2.1 Add the router macro `LagrangeWeb.Shell.Router.lagrange_screens/1`: it finds every module under the router project's `elixirc_paths` that calls `use LagrangeWeb.Screen`, compiles it with `Code.ensure_compiled!/1`, records the files as `@external_resource` and recompiles the router through `__mix_recompile__?/0` when the set of screen files changes, raises a compile error naming both screens on a duplicate `key` or an overlapping `path`, and mounts each screen with `Backpex.Router.live_resources/3`; add the navigation component on `LagrangeWeb.Shell.UI.SideNav` (one `side_nav_group` per `area`, one item per screen title) fed by the router's screen list; verify `web-shell/FR-429/S2` and `web-shell/FR-427/S1`; oracle: comparing paths for equality instead of overlap lets `/catalog/items` and `/catalog/items/:id` from two screens compile, and a menu built from a hand-kept list leaves S1's new screen out.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/router/screens.ex -- overlap?/2 compared paths for equality
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/declaration_test.exs:43 -- "a path under another screen's path fails naming both"
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/router.ex -- __screens__/0 kept only a hand-kept list of keys (:units, :items)
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/router_test.exs:15 -- "a new screen module answers at its path and is listed under its area"
- [x] 2.2 Route a screen that names `live_view` to that module instead of Backpex, keeping its path, its navigation entry and its place in the router's screen list; verify `web-shell/FR-428/S1` and a case in `test/lagrange_web/screen/own_live_view_test.exs` that a field's own Backpex module replaces the default drawing; oracle: a router that skips screens with `live_view` drops S1's title from the navigation.
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/shell/router.ex -- __screens__/0 rejected screens with live_view
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/own_live_view_test.exs:15 -- "a screen with its own LiveView draws it at its path and keeps its navigation entry"
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/screen/dsl.ex -- mapped every Decimal field to LagrangeWeb.Screen.Decimal, own module or not
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/screen/own_live_view_test.exs:27 -- "a field's own Backpex module replaces the default drawing"

## 3. Derived suite

- [x] 3.1 Add the `:screen` kind to `LagrangeWeb.Surface.Test` in `lagrange_test_kit_web`: for each screen and each item action it declares, one check keyed `surface:screen:<key>/<action>` that finds the control by its action key, runs it as an actor the policy allows and asserts the action ran, and asserts the control is absent for an actor the policy refuses; register a fixture screen declaring `archive` in the kit's fixture app; verify `testing/FR-1013/S1`; oracle: a fixture renderer that drops the `archive` control fails the allowed-actor check, and one that draws it for every actor fails the refused-actor check.
  Fault-injection: packages/lagrange_test_kit_web/test/support/fixture/stock.ex -- the archive policy forbade everyone, so the card drew no archive control
  Caught-by: packages/lagrange_test_kit_web/test/fixture/screen_test.exs:2 -- "surface:screen:crates/archive"
  Fault-injection: packages/lagrange_test_kit_web/test/support/fixture/stock.ex -- the archive policy allowed everyone, so the card drew the control for every actor
  Caught-by: packages/lagrange_test_kit_web/test/fixture/screen_test.exs:2 -- "surface:screen:crates/archive"

## 4. Gates

- [x] 4.1 Run `mix precommit` and `openspec validate derive-screens-from-declarations --strict`.
