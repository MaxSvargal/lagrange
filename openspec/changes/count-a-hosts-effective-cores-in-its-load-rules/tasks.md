## 1. The effective cores

- [x] 1.1 Write `deployment/FR-538/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_cores_test.exs`. Use two `/proc/stat` fixture files named by `LAGRANGE_LANE_GATE_STAT`, a load file named by `LAGRANGE_LANE_GATE_LOADAVG`, and a stub `nproc` printing 32, in the way of `loop_host_lane_gate_test.exs`. S1 is red on the base, which admits the prepush under the ceiling 48. Then add the cores, the sample and the refusal lines of design D1 and D2 to `lagrange-lane-gate`. Oracle: a share taken over all ticks instead of the wanted ticks gives 23 cores, a ceiling of 34.5 and an admitted S1. {tokens: 35000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_cores_test.exs test/loop_host_lane_gate_test.exs test/loop_host_lane_gate_aged_test.exs` green.

## 2. The role variables

- [x] 2.1 After 1.1, write `deployment/FR-539/S1` to `S3` first in `packages/lagrange_host/test/loop_host_load_rules_env_test.exs`, as a local play in the way of `loop_host_lane_gate_env_test.exs`. S1 is red on the base, which has no such variables. Then add the two defaults, the assert of design D4, the lane-gate env lines and the prepush env lines of design D3. Oracle: rendering `GATEHOUSE_SEAT_CPUS` with cores 0 fails S2. {after: 1.1} {tokens: 25000}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_load_rules_env_test.exs test/loop_host_lane_gate_env_test.exs test/loop_host_prepush_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate count-a-hosts-effective-cores-in-its-load-rules --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 After 3.1 lands, set `lagrange_loop_load_per_cpu` in the check host's inventory, drop the row-env `LANE_GATE_LOAD_PER_CPU`, put `lagrange_loop_lane_gate_floor` back to 4 and converge. Then record MEASURED in `docs/agents/measurements.md` over 3 days of lane gate run logs: the share of prepush reds with a timeout against the 33% baseline, and the highest five-minute load at which a prepush was admitted. Verify the row names the host, the window and the counts. {after: 3.1} {no-behavior: an inventory change and a measurement; the logic is graded by 1.1 and 2.1} {tokens: 10000} {tier: standard}
