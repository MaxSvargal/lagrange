## 1. Behaviour (`landing/FR-004`, `landing/FR-005`, `landing/FR-006`, `landing/FR-007`, `spec-process/FR-006`)

- [x] 1.1 Write `landing/FR-004/S1` in `packages/gatehouse/test/gatehouse/hotfix_land_gates_module_test.exs` (a fixture product whose gates module sits only on its compile path), red on the base with `ResherGates.LoopGates.steps/1 is undefined`'s shape; then prepend the project's compile path in `packages/gatehouse/lib/gatehouse/hotfix_land.ex` rehearsal. Fault-injection plan: drop the `Code.prepend_path` line. {tokens: 30000} {tier: standard}
  Verify: `mix test test/gatehouse/hotfix_land_gates_module_test.exs` in packages/gatehouse green.
  Fault-injection: packages/gatehouse/lib/gatehouse/hotfix_land.ex:293 -- replaced the `Code.prepend_path` call with `:ok`
  Caught-by: packages/gatehouse/test/gatehouse/hotfix_land_gates_module_test.exs:25 -- the rehearse step reads the product's gates module from the project's compile path
- [x] 1.2 Write `landing/FR-005/S1`, `landing/FR-005/S2` and `landing/FR-006/S1` in `packages/gatehouse/test/gatehouse/merge_drivers/append_test.exs`, and the landing cases in `packages/gatehouse/test/gatehouse/hotfix_land_test.exs` and `ops/test/land_test.exs`; then `Gatehouse.MergeDrivers.Append` in `packages/gatehouse/lib/gatehouse/merge_drivers/append.ex`, called on a failed merge by `packages/gatehouse/lib/gatehouse/hotfix_land.ex` and `ops/lib/ship.ex`. Fault-injection plan: drop the comma rule; accept a changed line as an append. {tokens: 60000} {tier: standard}
  Verify: the three test files green.
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers/append.ex:80 -- dropped the comma rule for a base line that gained a comma
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers/append_test.exs:21 -- two items appended after the same last item land both, each with its comma
  Fault-injection: packages/gatehouse/lib/gatehouse/merge_drivers/append.ex:81 -- accepted a changed line as an append
  Caught-by: packages/gatehouse/test/gatehouse/merge_drivers/append_test.exs:66 -- a conflict that changes a line refuses, naming its files, and changes nothing
- [x] 1.3 Write `landing/FR-007/S1` in `packages/gatehouse/test/gatehouse/worktrees_prune_test.exs`; then `Gatehouse.Worktrees.remove/3` clears the `_build/as-USER` copies as their accounts through `Gatehouse.WorktreeRemoval.clear/2`, and `Gatehouse.Worktrees.Prune` passes its `:removal` option. Fault-injection plan: skip the clear. {tokens: 30000} {tier: standard}
  Verify: `mix test test/gatehouse/worktrees_prune_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/worktrees.ex:50 -- skipped the `WorktreeRemoval.clear/2` call
  Caught-by: packages/gatehouse/test/gatehouse/worktrees_prune_test.exs:76 -- a landed lane's build copy of another account goes as that account; an unlanded one stays
- [x] 1.4 Write `spec-process/FR-006/S1` in `packages/gatehouse_openspec/test/task_commit_test.exs`; then one marker pattern in `packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex` read by task_commit, task_ledger, lane and debt. Fault-injection plan: narrow the pattern to `{no-behavior:`. {tokens: 20000} {tier: standard}
  Verify: the task commit, ledger, tier, ready, lane report and debt tests green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/tier.ex:141 -- narrowed the marker pattern to `{no-behavior:`
  Caught-by: packages/gatehouse_openspec/test/task_commit_test.exs:435 -- a tick marked with each other form of the marker needs no records

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate land-without-a-person-or-a-host-script --strict`, and the 178 precommit gate. Verify each exits 0. {tokens: 10000} {tier: gate}
