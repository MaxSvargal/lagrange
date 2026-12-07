## 1. Announce and hold

- [x] 1.1 Write `coding-loop/FR-362/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/ask_row_test.exs` with a temp verdict stream; S1 is red on the base, where a park writes no row. Then append the `ask` and `closed` rows from `park_kept/6`, `answer` and `withdrawn/3`. Verify S1, S2 and the existing parking tests. Oracle: a row written only on the inbox read misses S1's timing; a `closed` row missing on withdraw fails S2 for a withdrawn run.
  Verify: `MIX_ENV=test mix test test/lagrange/loop/ask_row_test.exs` in `packages/lagrange_loop` (3 tests, 0 failures); `mix precommit` exit 0. The rows are written by the `TaskRun` `:park`, `:resume` and `:fault` actions (`Lagrange.Loop.Store.Announce`), so every park path writes one.
  Fault-injection: dropping the `:park` hook fails S1 and S2; dropping the `:fault` hook fails S2 on `closed[copy.id]["how"] == "withdrawn"`.
  Caught-by: `ask_row_test.exs` `coding-loop/FR-362/S1`, `coding-loop/FR-362/S2`.
- [x] 1.2 Write `coding-loop/FR-363/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs`; S1 is red on the base, where a new run starts a session on task 2.1. Then add the store read of design D1 before `run_task` and the fold count of D2. Verify S1 to S3 and the `coding-loop/FR-313` tests. Oracle: holding by change alone, not task, holds X's other tasks and fails S1's second change setup; a fold that replaces the item drops `raised` and fails S2.
  Verify: `MIX_ENV=test mix test test/lagrange/loop/parked_task_hold_test.exs` (3 tests, 0 failures); the whole `packages/lagrange_loop` suite, `FR-313` included (418 passed); `mix precommit` exit 0.
  Fault-injection: holding by change alone (dropping `&1.task in ids` in `Runner.hold_parked/3`) fails S1 on `[request] = ScriptedAgent.requests(script)`; a fold that resets `raised` to 1 fails S2 on `"raised 2 times"`.
  Caught-by: `parked_task_hold_test.exs` `coding-loop/FR-363/S1`, `coding-loop/FR-363/S2`.

## 2. Rule answers

- [x] 2.1 After 1.2, write `coding-loop/FR-364/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/base_conflict_rule_test.exs` with fixture repositories carrying `.gitattributes` drivers and a stubbed gate; S1 is red on the base, where the ask waits. Then add the rule of design D3 to D5. Verify S1 to S4. Oracle: qualifying an ask when any one path has a driver merges `runner.ex` in S3; answering before the gate passes S1 and fails S4.
  Verify: `MIX_ENV=test mix test test/lagrange/loop/base_conflict_rule_test.exs` (4 tests, 0 failures); the whole `packages/lagrange_loop` suite (422 passed); `mix precommit` green except `loop.rehearsal`, which needs a rehearsal of lib tree `838352c44bc5b1c2a71195be3755f55316ff289e` on a host with the agent token.
  Fault-injection: qualifying the ask when any one path is covered (`Enum.all?` over nil rules in `BaseRule.attempt/4`) fails S3 on `"no rule covers lib/lagrange/loop/runner.ex"`; skipping the gate in `BaseRule.merge/5` fails S4, which converges instead of waiting.
  Caught-by: `base_conflict_rule_test.exs` `coding-loop/FR-364/S3`, `coding-loop/FR-364/S4`.

## 3. Gates

- [x] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate answer-the-loops-repeated-asks-by-rule --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
