## 1. The rule (`verification/FR-9162`, `verification/FR-9164`, `verification/FR-9165`)

- [x] 1.1 Port RESHER's call graph to `packages/gatehouse/lib/gatehouse/ui_reachability/calls.ex` (`Gatehouse.UiReachability.Calls`), keeping each module's relative file from its `debug_info`; write the fixture product and its tests in `packages/gatehouse/test/gatehouse/ui_reachability_test.exs` first. {tokens: 30000} {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/ui_reachability/calls.ex -- `action_call/3` for `@builders` returns `nil`.
  Caught-by: packages/gatehouse/test/gatehouse/ui_reachability_test.exs -- "an action no screen calls and no row lists is named with its resource file" (`UiReach.Customer#register` is named).
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/ui_reachability_test.exs` green.
- [x] 1.2 Port the check to `packages/gatehouse/lib/gatehouse/ui_reachability.ex` (`Gatehouse.UiReachability.check/1`) with the product names derived or set: routes from `router.__routes__/0` matched by segments, modules compiled from `test/` dropped, tasks from `lib/` and `release:`, the rows' kinds unchanged. {tokens: 40000} {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/ui_reachability.ex -- `follow_module/3` also follows paths from every module, reachable or not (seed the walk with every route); `debt_findings/2` drops the `debt_added` branch.
  Caught-by: packages/gatehouse/test/gatehouse/ui_reachability_test.exs -- "a route reached by a link from a reachable screen holds; an island and an unlinked route do not" and "each row is checked: its form, its target, its staleness, its proof and its debt".
  Verify: as 1.1.
- [x] 1.3 The shipped rule `packages/gatehouse/lib/gatehouse/source_rules/ui_reachability.ex` (`Gatehouse.SourceRules.UiReachability`): silent without `source_rules: [ui_reachability:]`; with it, the app's ebin and `:ash_domains`, the rows under `exemptions:`, the base's rows by `git show`, the open change ids; findings at their file and line, new rows `report: true`. {tokens: 15000} {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/source_rules/ui_reachability.ex -- `findings/4` puts `dir` as every finding's file.
  Caught-by: packages/gatehouse/test/gatehouse/ui_reachability_test.exs -- "the source rule is silent without its section and reads the product's rows with it".
  Verify: as 1.1.

## 2. Derived screens (`verification/FR-9163`)

- [x] 2.1 `packages/gatehouse/lib/gatehouse/ui_reachability/declarations.ex` (`Gatehouse.UiReachability.Declarations`): the actions an `sdui` section targets; the walk expands a reached declaration literal into them, and a LiveView whose `mount/3` names one is a reached route. {tokens: 20000} {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/ui_reachability/declarations.ex -- drop the `target(%{target: {:ash_action, action}}, resource)` clause; packages/gatehouse/lib/gatehouse/ui_reachability.ex -- drop `derived` from the start paths of `reachable_routes/4`.
  Caught-by: packages/gatehouse/test/gatehouse/ui_reachability_test.exs -- "every action the UI declaration targets is reached, with no screen code calling it" (`ship` is missing) and "a LiveView that mounts a UI declaration is reached without navigation".
  Verify: as 1.1.

## 3. Docs and gates

- [x] 3.1 {no-behavior: docs} Name the rule and its section in `packages/gatehouse/usage-rules.md` and `packages/gatehouse/CHANGELOG.md`. Verify: `mix gatehouse.step usage_rules` green. {tier: mechanical}
- [x] 3.2 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `openspec validate check-ui-reachability-on-the-platform --strict` and the lane's precommit gate. Verify each exits 0. {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
- [x] 3.3 {needs: person} {no-behavior: a product's adoption} After landing, RESHER writes the `source_rules:` lines, turns its baselined findings into `debt` rows, and deletes `ResherGates.UiReachability`, `ResherGates.BeamCalls` and `mix resher.ui.reachability`. {tier: mechanical} {no-behavior: moved to adopt-finished-platform-changes-in-the-products}
