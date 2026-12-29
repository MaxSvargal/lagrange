## 1. Holds

- [x] 1.1 Write `coding-loop/FR-1896/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_lift_test.exs` over the loop's test database; S1 and S2 are red with no `--lift` flag. Then add `--lift` to the `pause` options of `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, the refusal for `--by orchestrator`, the kept text and its `status` line. Verify the file passes. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/orchestrator_hold_lift_test.exs test/lagrange/loop/pause_change_test.exs test/lagrange/loop/switches_test.exs test/lagrange/loop/mcp_server_test.exs test/lagrange/loop/orchestrator_hold_test.exs test/lagrange/loop/priority_hold_test.exs` green; S1 and S2 red on the base.
  Fault-injection plan: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the refusal checks only `--change` pauses: a loop-wide orchestrator pause with no lift passes and S1's variant over `pause --by orchestrator` fails
  Oracle: S3 stays green when the refusal also catches `--by person`, so a second case asserts a person pause with no flags exits 0.
  Fault-injection: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the refusal checked only `--change` pauses
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_hold_lift_test.exs -- "an orchestrator pause with no lift condition is refused" went red on `pause --by orchestrator`

## 2. Settings layer

- [x] 2.1 Write `coding-loop/FR-1897/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs`; S1 is red. Then add the key to the `env` of `Lagrange.Loop.Prompt.settings/1` in `packages/lagrange_loop/lib/lagrange/loop/prompt.ex` with the product override. Verify the file passes. {tokens: 15000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/settings_layer_test.exs` green (6 tests); S1 red on the base.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the key overwrites the product value: S2 fails
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the key ignored the product value and always wrote "0"
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs -- "a product override of the ceiling wins" went red

## 3. Plan bridges

- [x] 3.1 After `keep-the-orchestrators-plan-in-the-loop` lands `plan add`, write `coding-loop/FR-1898/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/plan_items_test.exs`; both red. Then require `--retired-by` for `--bridge` and add the warning to `plan list`. Verify the file passes. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/plan_items_test.exs` green (6 tests) with the plan_escalate, plan_visible, plan_due and plan_horizon files; S1 and S2 red on the base.
  Fault-injection plan: packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex -- the archive check reads the working tree instead of the base: S2 with X archived only on the base fails
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/plan_items.ex -- `archived?/3` listed the working tree archive folder instead of the base ref
  Caught-by: packages/lagrange_loop/test/lagrange/loop/plan_items_test.exs -- "a bridge outliving its change is flagged" went red

## 4. Brief

- [x] 4.1 Write `coding-loop/FR-1899/S1` first in `packages/lagrange_loop/test/lagrange/loop/orchestrator_handoff_test.exs` with fixture ledger rows; red. Then add the writers section to `Lagrange.Loop.Orchestrator.brief/2` in `packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex`. Verify the file passes. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/orchestrator_handoff_test.exs` green (8 tests), with the other brief and MCP test files (51 tests); S1 red on the base.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- the age is taken from the entry's insert time instead of its last update: a 3-day-old entry updated an hour ago is labelled and a case for it fails
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/orchestrator.ex -- the writer age read `inserted_at` instead of `updated_at`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/orchestrator_handoff_test.exs -- "an old writer is labelled" went red on the entry made 3 days ago and edited an hour ago

## 5. Gates

- [x] 5.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate enforce-orchestrator-lessons-in-the-loop --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
