## 1. The queue

- [ ] 1.1 Write `deployment/FR-533/S1` to `S4` first in `packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs`, a local entry as in `loop_host_lane_gate_detach_test.exs`, with `demo` at 2 seats, fixture gates that sleep, `LANE_GATE_POLL_S=1` and a stub load file. S1 is red on the base, which exits 75 for A and B. Then add the queue directory, the queued state and the order of design D1, and the same-tree check of design D2, to `lagrange-lane-gate`. Oracle: an entry that claims whenever a seat is free, without reading the queue, lets C pass A in S2. {tokens: 45000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_queue_test.exs test/loop_host_lane_gate_detach_test.exs test/loop_host_lane_gate_aged_test.exs test/loop_host_lane_gate_hangup_test.exs` green.
- [ ] 1.2 After 1.1, write `deployment/FR-534/S1` to `S3` first in the same file. S2 is red on the base, which has no `cancel`. Then add `queued N` to the state line, `cancel`, the expiry and the queue lines of `heavy status`, and write `LANE_GATE_MAX_QUEUE_S` into `lane-gate-<repo>.env` from the role's defaults. Oracle: an expiry that compares against the run's start rather than its arrival never expires R1 in S3. {after: 1.1} {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_queue_test.exs test/loop_host_lane_gate_env_test.exs` green.

## 2. Strays

- [ ] 2.1 Write `deployment/FR-535/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_stray_test.exs`. Use a stub `/proc` root and a stub `ps` that the entry reads through `LANE_GATE_PROC_ROOT`, and a stub `kill` that records its signals. S1 is red on the base, which neither lists nor ends the stray. Then add the sweep of design D3 to `lagrange-lane-gate`. Oracle: a sweep that skips the parent check ends the VM in S2. {after: 1.2} {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_stray_test.exs test/loop_host_lane_gate_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate queue-a-detached-lane-gate-run-instead-of-refusing-it --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 2.1} {tokens: 15000} {no-behavior: gate runs; no logic}
- [ ] 3.2 After 3.1 lands and the role converges on the check host, record MEASURED in `docs/agents/measurements.md` over a window of at least 11 hours of lane gate run directories, against the baselines in proposal.md: the exit 75 entries by gate, the queued wait per tree (median and longest), the admissions that went ahead of an earlier waiter, and the strays found and ended. Verify the row names the host, the window and the counts. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1 to 2.1} {tokens: 10000}
