## 1. The run's cost (target: every finished lane-gate run on 178 has a runs.tsv row with a peak)

- [ ] 1.1 Write `testing/FR-1586/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_cost_test.exs` with a fixture cgroup tree named by `LAGRANGE_LANE_GATE_CGROUP_ROOT` and a stub `systemd-run` and `systemctl`, in the way of `packages/lagrange_host/test/loop_host_lane_gate_test.exs`. S1 is red on the base, which writes no cost line. Then add the reads, the sampler and the row of design D1 to D3. Oracle: anon taken from the last sample instead of the highest gives 2048 MB in S1. {tokens: 40000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- read `memory.peak` in `cleanup` after the unit ended; the collected unit gives `-` in S1.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- write the row only on exit 0; S2 has no row.

## 2. The status (target: heavy status names each holder's memory)

- [ ] 2.1 Write `testing/FR-1587/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_status_cost_test.exs` with a fixture cgroup root and a stub `systemctl`, then add the figures of design D4 to `Gatehouse.HeavyRun.Queue.status/0`. Oracle: a status that raises on a gone unit fails S2. {tokens: 25000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- print `memory.current` as the peak; S1 shows 2048/2048.

## 3. Gates and measurement

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate record-each-gate-runs-memory-peak-and-cpu-seconds --strict` and one 178 lane gate. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 8000}
- [ ] 3.2 {needs: host 178} One week after 178 converges with 1.1, record MEASURED in design.md the median and largest peak and CPU seconds per repository and gate from `runs.tsv`. {after: 3.1} {no-behavior: a measurement} {tokens: 4000}
