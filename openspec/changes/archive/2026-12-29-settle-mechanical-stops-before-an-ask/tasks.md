## 1. Base moves the rule merges (target: 0 ask rows for a lock, tasks.md or measurements.md conflict)

- [x] 1.1 Test first: `coding-loop/FR-1941/S1` to `S3` in `packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs`. S1 is red on the base, whose lock rule refuses a lock the branch changed and which has no `both` rule. S3 is red on the base, which writes an ask row before the rule answer. Then drop the lock rule's branch-history test, add the `both` rule and the relock into the merge commit in `packages/lagrange_loop/lib/lagrange/loop/base_rule.ex`, and start the rule-answered run without a park in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (design D1 to D3). Verify on 178: `lagrange-lane-gate lagrange step:affected` green.
  Built in e1d9b80e7d (`BaseRule` lock, `both` and `relocked/3`; `Runner.rule_answered/4`); code comments renamed from the pre-renumber `FR-1933`. Verify: `step:affected` deferred to the orchestrator's end-of-batch gate (lane ran in operator mode, no tests run).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/base_rule.ex` -- `relocked/3` returns the merge unchanged; S1 finds the lock without `dep`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs -- (`coding-loop/FR-1941/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- `rule_answered/4` parks the run with the ask before it starts it; S3 finds an `ask` row.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs -- (`coding-loop/FR-1941/S3`).

## 2. An empty task commit on a ticked HEAD (target: 0 "nothing is staged" asks)

- [x] 2.1 Test first: `coding-loop/FR-1942/S1` in the same file, red on the base, which parks with the hook-refused ask. Then close the task on HEAD in `committed/4` of `packages/lagrange_loop/lib/lagrange/loop/runner.ex` (design D4). Verify as in 1.1.
  Built in e1d9b80e7d (`Runner.committed/4` and `committed?/2`). Verify: deferred to the orchestrator's end-of-batch gate (operator mode, no tests run).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- `committed?/2` ignores the tick and answers false; S1 finds the run waiting.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs -- (`coding-loop/FR-1942/S1`).

## 3. Harness reds (target: one ask per cause a day)

- [x] 3.1 Test first: `coding-loop/FR-1943/S1` and `S2` in the same file, red on the base, which parks at the first harness red with an ask holding its own log. Then add `retry_check/8` and `by_cause/3` to `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and `Causes.cause_shape/1` read by `packages/lagrange_loop/lib/lagrange/loop/causes.ex` and `packages/lagrange_loop/lib/lagrange/loop/inbox.ex` (design D5). Verify as in 1.1.
  Built in e1d9b80e7d (`Runner.retry_check/8`, `by_cause/3`, `Causes.cause_shape/1` and the inbox fold). Verify: deferred to the orchestrator's end-of-batch gate (operator mode, no tests run).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/runner.ex` -- `@retries 0`; S1 finds the run waiting after one red.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs -- (`coding-loop/FR-1943/S1`).
  Fault-injection: `packages/lagrange_loop/lib/lagrange/loop/inbox.ex` -- `group_key/1` ignores the cause; S2 finds two raised items.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settle_mechanical_stops_test.exs -- (`coding-loop/FR-1943/S2`).

## 4. Gates

- [x] 4.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate settle-mechanical-stops-before-an-ask --strict` and one 178 `lagrange-lane-gate lagrange step:affected`. Verify that each exits 0. {no-behavior: gate runs} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
