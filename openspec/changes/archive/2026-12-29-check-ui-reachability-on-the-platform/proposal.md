## Why

The owner, 2026-12-11 (chat, translated): "Everything must be on the platform only!", and on "Lagrange has no extension point": "But it does!".

Today the UI reachability gate is a product-side copy: RESHER's `resher@ee8d3961f1:tools/gates/ui_reachability.ex:1` (`ResherGates.UiReachability`, 971 lines), its call graph `resher@ee8d3961f1:tools/gates/beam_calls.ex:1` (420 lines) and the task `resher@ee8d3961f1:tools/mix/tasks/resher.ui.reachability.ex:1`, run in RESHER's `mix prepush` (`resher@ee8d3961f1:docs/agents/gates.md:39`). It proves that every Ash action is called from a screen or listed with a kind and a reason in `config/ui_reachability/*.txt`, that every LiveView route is reachable from the navigation, and that every task is listed. Nothing in it is RESHER's own but its navigation registry, its release module and its route prefixes; a second Ash and Phoenix product would copy it again.

And it does not see derived screens. An `ash_sdui` screen (`use AshSDUI.LiveResource, ui: UI, view: :index`) runs its actions through the library's runtime, so the walk finds no call and every action an `ui_intent`, a view or a form targets must be listed by hand, one row per action, though the declaration already says which screen runs it.

## Evidence

- `resher@ee8d3961f1:tools/gates/ui_reachability.ex:33`: `@excluded_prefixes ~w(/api /healthz /auth /dev /test)`; `resher@ee8d3961f1:tools/gates/ui_reachability.ex:148`: `navigation_paths/0` reads `ResherWeb.Navigation.areas/0`; `resher@ee8d3961f1:tools/gates/ui_reachability.ex:117`: `tasks(beams, release \\ Resher.Release)`; `resher@ee8d3961f1:tools/gates/ui_reachability.ex:606`: `test_module?/1` matches `ResherTest.*` by name. These are the only product names in it.
- RESHER main's `config/ui_reachability/` holds 25 files of rows; its `.ui-reachability-baseline` holds 130 findings.
- `ash_sdui@c20b796dc1:lib/ash_sdui/resource/info.ex:33`: the `sdui` section holds `view`, `ui_intent`, `ui_field`, `ui_nested_form`, `ui_binding` and `ui_query` entities; `ash_sdui@c20b796dc1:lib/ash_sdui/intent.ex:60`: an intent without a target targets `{:ash_action, name}`; `ash_sdui@c20b796dc1:lib/ash_sdui/view.ex:499`: a view's action is its `action:`, else its `read_action:` for `index` and `show`, else `read`, `create`, `update` by its name.
- `packages/gatehouse/lib/gatehouse/source_rules.ex:117`: `Gatehouse.SourceRules.run/1` runs the rule modules `source_rules: [modules:]` names, in the `source_rules` step after `:compile` (`packages/gatehouse/lib/gatehouse/steps.ex:279`); a rule reads its own settings from that section (`packages/gatehouse/lib/gatehouse/source_rules.ex:148`), as `Gatehouse.SourceRules.AshWay` does.

## What Changes

- **A shipped source rule, `Gatehouse.SourceRules.UiReachability` (`verification/FR-9162`).** A product turns it on in `.gatehouse.exs` through the existing source rule mechanism: it names the module in `source_rules: [modules:]` and gives a `source_rules: [ui_reachability: [...]]` section with its `routers:`, and optionally `exemptions:` (default `config/ui_reachability`), `navigation:` (paths, or `{m, f, a}` returning them), `release:`, `excluded:` route prefixes and `app:`. The domains are the app's `:ash_domains`. The rule walks the app's compiled bytecode from the screen entry points (`Gatehouse.UiReachability`, `Gatehouse.UiReachability.Calls`) and names every action no screen calls and no row lists, with its resource's file.
- **Derived screens are reachable by construction (`verification/FR-9163`).** A UI declaration (an `sdui` section, inline or `for_resource:`) that a reached function names reaches every action it targets: an entity's `target: {:ash_action, a}` (an intent or a bulk action alike; an intent without a target names its own action), its `action:` and `read_action:`, a view's default action by its name, a form field's relationship read. A LiveView whose `mount/3` names a UI declaration is a derived screen, and its route is reached. No per-screen code and no row.
- **Routes (`verification/FR-9164`).** A LiveView route is reached from `/`, the navigation paths, the `public` rows and the derived screens, through the screen modules and their `~p` links; an island of screens linking each other is not. A navigation path no route serves is a finding.
- **Rows stay product data, checked by the platform (`verification/FR-9165`).** The row format and kinds are RESHER's, unchanged, so its 25 files move as they are: `debt` (with the open change that closes it, and no new debt against the base), `operator`, `public`, and the proven kinds `background`, `system`, `called_by`, `dispatch`, `loaded`, `library`, `api_only`. A malformed row, an unknown target, a stale row and an unproven row are findings at their file and line; a new non-debt row is a reported note for review.
- **Product side, after this lands (not in this change).** RESHER deletes `ResherGates.UiReachability`, `ResherGates.BeamCalls` (if nothing else uses it) and `mix resher.ui.reachability`, and writes the `source_rules:` lines.

## Non-Goals

- A new extension point, behaviour or callback. The rule is a module of the existing `source_rules:` mechanism; its settings are its section's keys, as `AshWay`'s `lib:` and `seams:` are.
- RESHER's `.ui-reachability-baseline` and its two ceilings (`ui-debt`, `ui-human-exemptions`). `debt_added` already holds debt down against the base; a held finding becomes a `debt` row naming its change.
- Button visibility and policies: the walk proves a path in the code, not that a person may take it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-9162`, `verification/FR-9163`, `verification/FR-9164`, `verification/FR-9165` (added).
