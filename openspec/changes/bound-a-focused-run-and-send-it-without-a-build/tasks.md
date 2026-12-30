## 1. The lane gate

- [ ] 1.1 After `route-a-focused-test-and-a-compile-to-the-check-host` is on main, write `deployment/FR-599/S1` to `S3`, `deployment/FR-600/S1` to `S3` and `deployment/FR-601/S1`, `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_focused_seats_test.exs` (stubs of `loop_host_lane_gate_test.exs`, a scripted `/proc/loadavg`); every one but FR-599/S3 and FR-600/S3 is red on the base. Then add the bound, the seats and the admission (design D1 to D3). Verify the file passes and `mix gatehouse.step shellcheck` is clean. Oracle: a focused seat that a precommit takes fails FR-600/S1. {tokens: 35000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `+S` left out of a `test:` gate: FR-599/S1; the floor kept: FR-601/S1; the seat loop of every gate shared: FR-600/S1
- [ ] 1.2 Add `lagrange_loop_lane_gate_focused_seats` and `lagrange_loop_lane_gate_focused_cores` to the role's defaults, settings template and seat clones. Verify `packages/lagrange_host/test/loop_host_lane_gate_focused_seats_test.exs` covers the written settings. {after: 1.1} {tokens: 12000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-gate.env.j2 -- the setting left out: the settings test

## 2. The client

- [x] 2.1 Write `testing/FR-1554/S1` to `S4` first in `packages/lagrange_host/test/lane_run_test.exs` with a stub `ssh` and a stub `mix` that records calls; all red on the base, which has no such script. Then add `lagrange-lane-run` to the role's files and tasks (design D4). Verify the file passes and `mix gatehouse.step shellcheck` is clean. Oracle: a script that stages into the worktree's own index fails S1. {tokens: 30000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run -- the untracked files left out: S1; a 75 run here: S2; no wait bound: S3

## 3. Gates and the hosts

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check` and `openspec validate bound-a-focused-run-and-send-it-without-a-build --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: gate}
- [ ] 3.2 After the operator converges `loop_host` on both hosts and sets the focused seats on 178, record the cores of 130 and the refusals of 178 over one day in `docs/agents/measurements.md` as MEASURED. {after: 3.1} {no-behavior: a measurement} {tokens: 5000}
