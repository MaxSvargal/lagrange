## 1. Class and cause of each gate run (`coding-loop/FR-1925`)

- [x] 1.1 Write `coding-loop/FR-1925/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/gate_class_test.exs` over fixture gate results and fixture log files copied in shape from the gate logs of design.md, Evidence items 3 and 10; S1 is red on the base, which records only `outcome`. Then add `Lagrange.Loop.GateClass` with the ordered rules of design.md D2 and record `class` and `cause` where `packages/lagrange_loop/lib/lagrange/loop/runner.ex:3889` records the outcome.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex -- check the failed steps before the exit code; S1 classes the exit-0 run as lint and fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex -- count a timeout only on the first failed test; S2 classes the run as defect and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_class_test.exs` green on the 178 lane gate.
  Verify-result: not run by the lane (operator mode); the edit hook ran `gate_class_test.exs` green. `Runner.trace/5` records `class`, `cause` and the failed `tests` of each `gate_run`; rule 11 (flaky) needs other changes' runs, so the runner records `defect` and the report reclasses it.
  Fault-injection: planned, not run.
- [x] 1.2 After 1.1, write `coding-loop/FR-1925/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/gate_time_metrics_test.exs` over fixture events in the loop test database; both are red on the base, which has no `--gate-time`. Then add the option to `mix lagrange.loop metrics`.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/gate_class.ex -- count distinct runs instead of distinct changes for the flaky rule; the fourth change's two runs of `u_test.exs:9` turn flaky and S3 fails.
  Fault-injection plan: the metrics task -- compare only the tree, not the base, for a repeat; S4's fixture with a new base counts as a repeat and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/gate_time_metrics_test.exs` green on the 178 lane gate.
  Verify-result: not run by the lane (operator mode); the edit hook ran `gate_time_metrics_test.exs` green. The report reads `gate_run` events only; it classes events recorded before 1.1 from their outcome, failed steps and log.
  Fault-injection: planned, not run.

## 2. Harness reds back to a seat (`coding-loop/FR-1926`)

- [x] 2.1 After 1.1, write `coding-loop/FR-1926/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/harness_red_rerun_test.exs` over a fixture loop with a gate stand-in that returns the classed results in order; S1 and S2 are red on the base, which starts a coder turn. Then branch the runner's red handling (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:3582`) on the class.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- rerun every red, not only harness; S3 sees a rerun before the coder turn and fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- rerun without a bound; S2 sees a third gate run and fails.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/harness_red_rerun_test.exs` green on the 178 lane gate.
  Verify-result: not run by the lane (operator mode); the edit hook ran `harness_red_rerun_test.exs` green (3 of 3). The park keeps `TaskRun.kind` `harness` (its constraint allows no `harness:<cause>`); the ask opens with `harness:<cause>:` and the verdict records `cause`. A recorded harness red is not reused (`coding-loop/FR-526`) unless it is a wall-time stop.
  Fault-injection: planned, not run.

## 3. Gates and the probe

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate cut-red-and-harness-gate-time --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.1} {tokens: 10000} {tier: standard}
- [ ] 3.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here, with the week's hours per class beside the figures of design.md, Evidence item 1. Verify: dated after the newest commit of this change, `exit 0`. {after: 3.1} {tokens: 3000} {tier: standard}
