## 1. Gate events (`testing/FR-1386`, `FR-1387`)

- [ ] 1.1 Write `testing/FR-1386/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_rows_test.exs`; red with rows for ran steps only. Then stamp each step's ready time in the gate runner and make `Gatehouse.Catches.write_events/4` append a `gate_step` per result with `queued_ms` for ran steps. Verify S1 and S2. Oracle: `queued_ms` from the run's start instead of the step's ready time reads 4000 for a step behind a 2 s dependency in S2's variant. {tokens: 35000}
- [ ] 1.2 Write `testing/FR-1387/S1` first in `packages/gatehouse/test/gatehouse/run_env_test.exs` with a version seam; red with no `env`. Then hash the versions, lock files and image digest into `env` on `gate_run`. Verify S1. Oracle: a hash over the tree instead of the lock files gives equal values for the two OTP versions. {tokens: 20000}

## 2. Metrics (`verification/FR-1351` to `FR-1354`)

- [ ] 2.1 After 1.2, write `verification/FR-1351/S1` and `S2` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs`; red with no cause table. Then add the reds by cause to `Gatehouse.OpenSpec.Metrics` and its report. Verify S1 and S2. Oracle: drift checked before flaky counts a flaky red on a new toolchain as drift. {tokens: 30000}
- [ ] 2.2 Write `verification/FR-1352/S1` first in `packages/gatehouse_openspec/test/mix/tasks/gatehouse_lane_new_test.exs`; red with no event. Then time the stages of `mix gatehouse.lane.new` and append `lane_setup`; add its weekly median and p90. Verify S1. {tokens: 20000}
- [ ] 2.3 Write `verification/FR-1353/S1` and `FR-1354/S1` first in `metrics_test.exs`; red with no tables. Then count rewritten task lines from `git log -p` of `tasks.md` after the first `lane_started`, and split `agent_usage` by model over landed tasks. Verify both. Oracle: a diff that counts the `[x]` line as a rewrite reads 2 in FR-1353/S1. {tokens: 30000}

## 3. Console (`monitoring-console/FR-011`)

- [ ] 3.1 After 2.1 to 2.3 and `watch-the-platform-from-a-console-app` task 3.1, write `monitoring-console/FR-011/S1` and `S2` first in `test/lagrange_console_web/delivery_test.exs`; red with no page. Then add the Delivery page. Verify S1 and S2. Oracle: a missing `lane_setup` read as 0 s fails S2. {tokens: 45000}

## 4. Prove

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate record-the-delivery-figures-the-console-reads --strict`. Verify each exits 0. {tokens: 10000}
