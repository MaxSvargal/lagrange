## 1. Admission (target: idle CPU share while a run waits on the host under 5%)

- [x] 1.1 Write `deployment/FR-1586/S1` to `S4` first in `packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs`, with fixture files named by `LAGRANGE_LANE_GATE_PRESSURE`, `LAGRANGE_LANE_GATE_MEMINFO` and `LAGRANGE_LANE_GATE_LOADAVG`, a stub `nproc` and a stub `systemctl` for the admitted unit's `memory.current`, in the way of `packages/lagrange_host/test/loop_host_lane_gate_test.exs`. S1 is red on the base, which refuses on the floor. Then add the reads and the refusal lines of design D1 to D4 to `lagrange-lane-gate`. Oracle: a sum that leaves out the admitted runs' growth admits S3's second case. {tokens: 40000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- read `some avg10` in place of `some avg60`; S2's fixture with avg10 under the bound admits.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- skip the floor only when pressure is under the bound; S1 is refused.
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_pressure_test.exs` (5 tests, S1 to S4 green; S1, S2 and S3 red on the base); `test/loop_host_lane_gate_cores_test.exs test/loop_host_lane_gate_aged_test.exs test/loop_host_lane_gate_test.exs` as on the base (the cores test's two verdict-reuse failures and the cost-admission test's setup_all failure fail on the base too).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `cpu_pressure` read `avg10=` in place of `avg60=`
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs:207 -- "pressure over the bound refuses" admitted the claim, and S1 refused on its avg10 of 30.00
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `host_busy` applied the idle floor before the pressure
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs:196 -- "a busy-looking load with idle CPU admits a precommit" refused on 0 idle cores
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the growth still due of the admitted runs left out (due 0)
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_test.exs:218 -- "a heavy run waits for its peak" admitted at MemAvailable 20000 MB
- [x] 1.2 After 1.1, write `deployment/FR-1587/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs` as a local play in the way of `packages/lagrange_host/test/loop_host_lane_gate_env_test.exs`, then add the four defaults, their assert and the env lines. Oracle: a missing assert lets S2 render `LANE_GATE_PEAK_MB_HEAVY=big`. {after: 1.1} {tokens: 20000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2 -- drop the `LANE_GATE_CPU_PRESSURE` line; S1 fails.
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_pressure_env_test.exs test/loop_host_load_rules_env_test.exs test/loop_host_filler_role_test.exs test/loop_host_lane_gate_env_test.exs` (10 tests, S1 and S2 green, both red on the base); `test/old_names_table_test.exs` fails its S1 on the base too (`lagrange_loop_load_per_cpu` undefined in its bare render).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2 -- dropped the `LANE_GATE_CPU_PRESSURE` line
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs:71 -- "the defaults render"
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/checkouts.yml -- dropped the assert on the fallback peaks and the reserve
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_pressure_env_test.exs:83 -- "a bad bound fails the play before the env files, naming the variable" rendered `LANE_GATE_PEAK_MB_HEAVY=big`

- [ ] 1.3 After 1.1, count a run whose gate is new by the peaks of its kind (`deployment/FR-1586/S5`): a `mix:` or `files:` gate names its tree or paths, so its key never repeats and each run was counted at 6144 MB. MEASURED 2026-12-26 on 178 since 22.12: `lagrange` `test` p95 895 MB, `resher` `format` 817 MB, `resher` `test` 5259 MB. {after: 1.1} {tokens: 15000}

## 2. Gates and measurement

- [ ] 2.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate admit-a-gate-run-by-cpu-pressure-and-free-memory --strict` and one 178 lane gate. Verify each exits 0. {after: 1.2} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
- [ ] 2.2 {needs: host 178} One week after 178 converges with 1.2, record MEASURED in design.md: per day the idle CPU share at each `the host is busy` refusal and the swap in use at 23:00, against 16% and 7.8 GB. {after: 2.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
