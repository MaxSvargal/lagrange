## 1. Admission (target: peak_load_ratio at most 1.0)

- [x] 1.1 Write first `packages/lagrange_host/test/loop_host_lane_gate_cost_admission_test.exs` for `testing/FR-1571/S1` to `S3` with a fixture state directory, a fake `/proc/loadavg` (`LAGRANGE_LANE_GATE_LOADAVG`) and a fake core count; red on the base, which admits by load alone. Then add the cost read, the admitted-cost files and the `cpu_s`/`wall_s` record to `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` (design D1). Verify `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_cost_admission_test.exs` passes and `shellcheck` is green. {tokens: 40000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- leave the admitted runs out of the sum
  Caught-by plan: packages/lagrange_host/test/loop_host_lane_gate_cost_admission_test.exs -- "a run that does not fit waits"
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a run with no history costs 0
  Caught-by plan: packages/lagrange_host/test/loop_host_lane_gate_cost_admission_test.exs -- "a run with no history counts as the largest cost"
  Fault-injection: not run (operator mode, no test runs in the lane)
  Caught-by: pending the orchestrator's gate run

## 2. The wall (target: wall_cut_with_alone_pending 0)

- [x] 2.1 Write first `packages/gatehouse/test/gatehouse/tests/alone_rerun_wall_test.exs` for `testing/FR-1572/S1` and `S2` with a fixture suite whose tests sleep past a short wall; red on the base, where the wall ends the run with exit 124. Then give the alone reruns their own budget in `Gatehouse.Tests.Lanes` and make the lane gate script end with exit 75 and `overload` when its wall meets pending reruns or an overloaded host (design D2). Verify the test file and the lane gate script tests pass. {after: 1.1} {tokens: 35000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- count the alone reruns in the suite's wall
  Caught-by plan: packages/gatehouse/test/gatehouse/tests/alone_rerun_wall_test.exs -- "a wall during alone reruns is an overload"
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- an `overload` for every failed rerun
  Caught-by plan: packages/gatehouse/test/gatehouse/tests/alone_rerun_wall_test.exs -- "a test that fails alone is still red"
  Decision: the effective rerun deadline is min(GATEHOUSE_RERUNS_UNTIL, rerun start + GATEHOUSE_ALONE_WALL_S) (orchestrator, FR-1572 against FR-1679); FR-1679 keeps holding, and at the wall the script reads the lock's progress/ and the load to choose between `overload` (75) and 124.
  Fault-injection: not run (operator mode, no test runs in the lane)
  Caught-by: pending the orchestrator's gate run

## 3. Gates and measurement

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate admit-check-host-gate-runs-by-their-measured-cost --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 3.2 {needs: host 178} One week after the check host converges with 2.1, record per day `peak_load_ratio` and `wall_cut_with_alone_pending` from the seat logs in design.md `## Evidence` as MEASURED against 1.6 and 1. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
