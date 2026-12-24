## 1. Cancel

- [ ] 1.1 Write `deployment/FR-541/S1` to `S4` first in `packages/lagrange_host/test/loop_host_lane_gate_cancel_test.exs`, a local entry as in `loop_host_lane_gate_detach_test.exs`, with stub `systemctl` and stub `mix gatehouse.heavy` that record their calls and keep a unit state file, `demo` at 2 seats and a fixture gate that sleeps. S1 is red on the base, which has no `cancel`. Then add `cancel seat N` and `cancel ID` of design D1, D2 and D4 to `lagrange-lane-gate`. Oracle: a cancel that kills the holder without the heavy run's ticket pass leaves seat 1's heavy run live in S1, and one that matches heavy runs by command line instead of the seat's clone cancels seat 2's heavy run. {tokens: 45000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_cancel_test.exs test/loop_host_lane_gate_hangup_test.exs test/loop_host_lane_gate_detach_test.exs` green.

## 2. The loaded unit and the freed seat

- [ ] 2.1 After 1.1, write `deployment/FR-542/S1` to `S4` first in the same file, the stub `systemctl` answering `show -p LoadState` from its state file. S1 is red on the base, which starts the unit and prints `Unit already loaded`. Then add the clearing of design D3 before `systemd-run`. Oracle: a clearing that tests only for a missing lock, not for a live holder, stops seat 1's unit in S3. {after: 1.1} {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_cancel_test.exs test/loop_host_lane_gate_test.exs` green.
- [ ] 2.2 After 2.1, write `deployment/FR-543/S1` and `S2` first in the same file. S1 is red on the base, which frees the seat and leaves the ticket. Then cancel the dead heavy run in `reclaim` and `free_holder`. Oracle: a sweep that skips the process check cancels the live ticket in S2. {after: 2.1} {tokens: 25000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_cancel_test.exs test/loop_host_lane_gate_aged_test.exs` green.

## 3. Gates and the real host

- [ ] 3.1 Run `mix precommit`, `mix gatehouse.openspec.check` and `openspec validate cancel-a-lane-gate-run-and-free-its-seat --strict`, then a prepush on the check host on the current main. Verify each exits 0. {after: 2.2} {tokens: 15000} {no-behavior: gate runs; no logic} {tier: standard}
- [ ] 3.2 After 3.1 lands and the role converges on the check host, record MEASURED in `docs/agents/measurements.md`: the `Unit already loaded` lines in the run directories' `entry.log` since the converge, and the hand stops of lane-gate units, against the baselines in proposal.md. Verify the row names the host, the window and the counts. {after: 3.1} {no-behavior: a measurement; the logic is graded by 1.1 to 2.2} {tokens: 10000} {tier: standard}
