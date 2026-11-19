## 1. Gate events (`testing/FR-1386`, `FR-1387`)

- [x] 1.1 Write `testing/FR-1386/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_rows_test.exs`; red with rows for ran steps only. Then stamp each step's ready time in the gate runner and make `Gatehouse.Catches.write_events/4` append a `gate_step` per result with `queued_ms` for ran steps. Verify S1 and S2. Oracle: `queued_ms` from the run's start instead of the step's ready time reads 4000 for a step behind a 2 s dependency in S2's variant. {tokens: 35000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/step_rows_test.exs` (3 tests, 0 failures).
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- `gate_step` events written for the steps that ran only, as before
  Caught-by: packages/gatehouse/test/gatehouse/step_rows_test.exs:21 -- "a cached step is counted per step" (2 events, not 3)
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- every step stamped ready at the run's start instead of when its waits ended
  Caught-by: packages/gatehouse/test/gatehouse/step_rows_test.exs:45 -- "a step behind a dependency waits from the dependency's end" (queued_ms 1013)
- [x] 1.2 Write `testing/FR-1387/S1` first in `packages/gatehouse/test/gatehouse/run_env_test.exs` with a version seam; red with no `env`. Then hash the versions, lock files and image digest into `env` on `gate_run`. Verify S1. Oracle: a hash over the tree instead of the lock files gives equal values for the two OTP versions. {tokens: 20000}
  Verify: `cd packages/gatehouse && mix test test/gatehouse/run_env_test.exs test/gatehouse/events_test.exs` (all pass).
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- the toolchain versions left out of the `env` hash
  Caught-by: packages/gatehouse/test/gatehouse/run_env_test.exs:23 -- "a changed toolchain changes the fingerprint"
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- the checkout's tree hashed in place of the lock files
  Caught-by: packages/gatehouse/test/gatehouse/run_env_test.exs:35 -- "a lock file enters the fingerprint and other files do not"

## 2. Metrics (`verification/FR-1351` to `FR-1354`)

- [x] 2.1 After 1.2, write `verification/FR-1351/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs`; red with no cause table. Then add the reds by cause to `Gatehouse.OpenSpec.Metrics` and its report. Verify S1 and S2. Oracle: drift checked before flaky counts a flaky red on a new toolchain as drift. {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metrics_test.exs` (all pass).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/delivery.ex -- drift checked before flaky
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:338 -- "a red on a known-green tree with a new toolchain is drift" (drift 2, the flaky red on env e3 among them)
- [x] 2.2 Write `verification/FR-1352/S1` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_lane_new_test.exs`; red with no event. Then time the stages of `mix gatehouse.lane.new` and append `lane_setup`; add its weekly median and p90. Verify S1. {tokens: 20000}
  Verify: `cd packages/gatehouse_openspec && mix test test/mix/tasks/gatehouse_lane_new_test.exs test/lane_new_test.exs test/gatehouse/open_spec/lane_new_warm_test.exs` (all pass); weekly median and p90 in metrics_test.exs:366.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/lane_new.ex -- the session hook's seconds folded into `copy_s`, no `hook_s`
  Caught-by: packages/gatehouse_openspec/test/mix/tasks/gatehouse_lane_new_test.exs:30 -- "a new lane records each stage"
- [x] 2.3 Write `verification/FR-1353/S1` and `FR-1354/S1` first in `metrics_test.exs`; red with no tables. Then count rewritten task lines from `git log -p` of `tasks.md` after the first `lane_started`, and split `agent_usage` by model over landed tasks. Verify both. Oracle: a diff that counts the `[x]` line as a rewrite reads 2 in FR-1353/S1. {tokens: 30000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metrics_test.exs` (all pass).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/history.ex -- a rewrite compared the whole line, box included
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:374 -- "a ticked task is not a rewrite" (read 2)
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/delivery.ex -- a model's tokens divided by its usage events, not the landed tasks
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:396 -- "two models share one landed task"

## 3. Console (`monitoring-console/FR-011`)

- [x] 3.1 After 2.1 to 2.3 and `watch-the-platform-from-a-console-app` task 3.1, write `monitoring-console/FR-011/S1` and `S2` first in `test/lagrange_console_web/delivery_test.exs`; red with no page. Then add the Delivery page. Verify S1 and S2. Oracle: a missing `lane_setup` read as 0 s fails S2. {tokens: 45000}
  Verify: `cd apps/lagrange_console && mix test test/lagrange_console_web/delivery_test.exs` (2 tests, 0 failures).
  Fault-injection: apps/lagrange_console/lib/lagrange_console/delivery.ex -- a range with no `lane_setup` read as 0 s
  Caught-by: apps/lagrange_console/test/lagrange_console_web/delivery_test.exs:72 -- "a figure with no events is not zero"
  Fault-injection: apps/lagrange_console/lib/lagrange_console/delivery.ex -- false reds counted from flaky alone, overload left out
  Caught-by: apps/lagrange_console/test/lagrange_console_web/delivery_test.exs:53 -- "false reds are shown apart" (read 30 %)
- [x] 3.2 After 3.1 (SCR-001), write `verification/FR-1354/S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs`; red with landed tasks from git only. Then append `task_landed` in `mix lagrange.land` and the loop runner's land step, take landed tasks from those events in `Gatehouse.OpenSpec.Metrics`, and show the landed figures on the Delivery page. Verify S2 and `monitoring-console/FR-011/S1`. Oracle: counting `loop_outcome` `converged` as landed reads 724 on the loop host's log. {tokens: 40000}
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/metrics_test.exs` (20 tests, 0 failures); `cd apps/lagrange_console && mix test test/lagrange_console_web/delivery_test.exs` (3 tests, 0 failures, FR-011/S1 among them); `cd ops && mix test test/land_batch_test.exs` (8 tests, 0 failures); `cd packages/lagrange_loop && mix test test/lagrange/loop/finish_test.exs` (11 tests, 0 failures).
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics.ex -- landings read from the git history only, `task_landed` events ignored
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs:435 -- "landed tasks come from task_landed events without git history" (landed 0)
  Caught-by: apps/lagrange_console/test/lagrange_console_web/delivery_test.exs:103 -- "landed figures come from task_landed events" (lead time not collected)
  Fault-injection: ops/lib/land_batch.ex -- the pushed batch appends no `task_landed`
  Caught-by: ops/test/land_batch_test.exs:276 -- "a pushed batch records one task_landed per task it lands"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the land step appends no `task_landed`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/finish_test.exs:68 -- "coding-loop/FR-020/S1 a passed change is archived and lands as one merge commit, unpushed"

## 4. Prove

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate record-the-delivery-figures-the-console-reads --strict`. Verify each exits 0. {tokens: 10000}
  Verify: `mix precommit` (passed, tree c3dba90a8c98, exit 0) and `openspec validate record-the-delivery-figures-the-console-reads --strict` (valid, exit 0). `mix openspec.check` exits 1 on base findings only, each present on main 869790182 and outside this change: `openspec.ids.check` (testing/FR-1378 and FR-1379 claimed by catch-landing-failures and rerun-only-load-sensitive-steps-on-overload), `openspec.status.check` and `ticked without a contract` (let-idle-production-apps-sleep, wait-for-room-instead-of-rolling-back), `spec refs` (openspec/specs/platform/spec.md naming apps/axonn); it reports SCR-001's `## Decision` without `By:`, `Date:`, `Rationale:`, not a failure.
