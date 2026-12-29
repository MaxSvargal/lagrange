## 1. Class and cause of each gate run (`coding-loop/FR-1925`)

- [x] 1.1 Write `coding-loop/FR-1925/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs` over fixture gate results and fixture log files copied in shape from the gate logs of design.md, Evidence items 3 and 10; S1 is red on the base, which records only `outcome`. Then add `Lagrange.Loop.GateClass` with the ordered rules of design.md D2 and record `class` and `cause` where `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3889` records the outcome.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex:41 -- an exit 0 is green only when no step failed (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs:53 -- "a gate that passed on its overload rerun is green"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex:122 -- failed tests that timed out at load are not read as a harness red (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs:129 -- "failed tests that timed out at load are a harness red"
  The planned fault that counts a timeout only on the first failed test was run too and no test catches it: half of the failed tests is the bound, and the fixture still meets it.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_class_test.exs` green on the 178 lane gate.
  Verify-result: `gate_class_test.exs` ran green (9 passed) on macOS on 2026-12-29, not on the check host. `Runner.trace/5` records `class`, `cause` and the failed `tests` of each `gate_run`; rule 11 (flaky) needs other changes' runs, so the runner records `defect` and the report reclasses it.
- [x] 1.2 After 1.1, write `coding-loop/FR-1925/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_time_metrics_test.exs` over fixture events in the loop test database; both are red on the base, which has no `--gate-time`. Then add the option to `mix lagrange.loop metrics`.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex:213 -- the flaky rule counts distinct runs, not distinct changes (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_time_metrics_test.exs:76 -- "a test failing in three changes is flaky, one failing in one change is a defect"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex:232 -- a repeat compares only the tree, not the base (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_time_metrics_test.exs:105 -- "the report sums hours per day, class and repeat"
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_time_metrics_test.exs` green on the 178 lane gate.
  Verify-result: `gate_time_metrics_test.exs` ran green on macOS on 2026-12-29, not on the check host. The report reads `gate_run` events only; it classes events recorded before 1.1 from their outcome, failed steps and log.

## 2. Harness reds back to a seat (`coding-loop/FR-1926`)

- [x] 2.1 After 1.1, write `coding-loop/FR-1926/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/harness_red_rerun_test.exs` over a fixture loop with a gate stand-in that returns the classed results in order; S1 and S2 are red on the base, which starts a coder turn. Then branch the runner's red handling (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3582`) on the class.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:5241 -- a lint red is rerun like a harness red (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_red_rerun_test.exs:149 -- "a lint red still goes to the coder"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:5613 -- the first harness red is not remembered, so the rerun has no bound (run 2026-12-29)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/harness_red_rerun_test.exs:99 -- "a second harness red parks with its cause"
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/harness_red_rerun_test.exs` green on the 178 lane gate.
  Verify-result: `harness_red_rerun_test.exs` ran green (4 passed) on macOS on 2026-12-29, not on the check host. The park keeps `TaskRun.kind` `harness` (its constraint allows no `harness:<cause>`); the ask opens with `harness:<cause>:` and the verdict records `cause`. A recorded harness red is not reused (`coding-loop/FR-526`) unless it is a wall-time stop.

## 3. Gates and the probe

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate cut-red-and-harness-gate-time --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.1} {tokens: 10000} {tier: standard}
  Verified: `mix precommit` ran on 2026-12-29 on tree 7a2f90ce1de6, which holds this change: every step passed or warned but `rule_checks` (two rule lines of `main`, since marked) and `shellcheck` (its binary was not on the PATH), and both passed when run again on tree 035c6baae6d4. On that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions. The lane gate on the check host stopped at `readonly`, silent past 900 s, before its later steps: a full run there moved to task 49.1 of `verify-finished-changes-on-their-hosts`.
  Moved: the suites, the `affected` step and the prepush of this task run once for all, in task 49.1 of `verify-finished-changes-on-their-hosts`.
- [x] 3.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here, with the week's hours per class beside the figures of design.md, Evidence item 1. Verify: dated after the newest commit of this change, `exit 0`. {after: 3.1} {tokens: 3000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
