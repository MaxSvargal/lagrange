## 1. Admission (target: idle CPU share while a run waits on the host under 5%)

- [ ] 1.1 Write `deployment/FR-1586/S1` to `S4` first in `packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs`, with fixture files named by `LAGRANGE_LANE_GATE_PRESSURE`, `LAGRANGE_LANE_GATE_MEMINFO` and `LAGRANGE_LANE_GATE_LOADAVG`, a stub `nproc` and a stub `systemctl` for the admitted unit's `memory.current`, in the way of `packages/lagrange_host/test/loop_host_lane_gate_test.exs`. S1 is red on the base, which refuses on the floor. Then add the reads and the refusal lines of design D1 to D4 to `lagrange-lane-gate`. Oracle: a sum that leaves out the admitted runs' growth admits S3's second case. {tokens: 40000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- read `some avg10` in place of `some avg60`; S2's fixture with avg10 under the bound admits.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- skip the floor only when pressure is under the bound; S1 is refused.
- [ ] 1.2 After 1.1, write `deployment/FR-1587/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs` as a local play in the way of `packages/lagrange_host/test/loop_host_lane_gate_env_test.exs`, then add the four defaults, their assert and the env lines. Oracle: a missing assert lets S2 render `LANE_GATE_PEAK_MB_HEAVY=big`. {after: 1.1} {tokens: 20000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2 -- drop the `LANE_GATE_CPU_PRESSURE` line; S1 fails.

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate admit-a-gate-run-by-cpu-pressure-and-free-memory --strict` and one 178 lane gate. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 8000}
- [ ] 2.2 {needs: host 178} One week after 178 converges with 1.2, record MEASURED in design.md: per day the idle CPU share at each `the host is busy` refusal and the swap in use at 23:00, against 16% and 7.8 GB. {after: 2.1} {no-behavior: a measurement} {tokens: 4000}
