## 1. The slot moves on at the commit (target: zero slot seconds held by the per-task check)

- [ ] 1.1 Write `coding-loop/FR-2026/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_task_commit_test.exs` with a fake gate that never answers; S1 is red on the base, where the run waits for the gate. Then make `Lagrange.Loop.Runner` commit, push and record `closed` before the check, and run the check against the commit outside the run (design D1). {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_task_commit_test.exs` green on the gate host.
  Fault-injection plan: (a) call the gate before the next task again: S1 times out waiting for task 2's turn; (b) skip the push: S1 finds no commit on the mirror.
- [ ] 1.2 Write `coding-loop/FR-2027/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/runner_fix_forward_test.exs`; both are red on the base, which has no fix task. Then turn a red verdict into a fix task at the head of the change and revert after two red fixes (design D2). {after: 1.1} {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_fix_forward_test.exs` green on the gate host.
  Fault-injection plan: (a) drop the verdict: S1 finds no fix task; (b) reset instead of revert: S2 finds the task commit gone from the branch history; (c) park on a harness red: S3 finds the run parked and the ask open.
- [ ] 1.3 Write `coding-loop/FR-2028/S1` first in `packages/lagrange_loop/test/lagrange/loop/runner_task_commit_test.exs`; red on the base, which runs a start check. Then delete `start_check/2` and its callers. {after: 1.1} {tokens: 15000} {tier: standard}
  Verify: the same test file green on the gate host.
  Fault-injection plan: keep the start check: S1 counts one gate run before the first turn.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check` and one 178 lane gate `step:affected`. Verify each exits 0. {after: 1.3} {no-behavior: gate runs} {tokens: 6000} {tier: standard}
- [ ] 2.2 After a day on 217, read the slot seconds held by checks from the `gate_run` and `turn` events. Verify they are under 5% of the slot-hours, against 25.5% measured on 2026-12-04. {after: 2.1} {no-behavior: measurement} {tokens: 6000} {tier: standard}
