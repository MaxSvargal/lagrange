## 1. The filler (target: CPU busy share on 178 over a day over 85%)

- [x] 1.1 Write `deployment/FR-1589/S1` to `S3` first in `packages/lagrange_host/test/loop_host_filler_test.exs` with fixture pressure, meminfo and mirror state and stub `systemd-run` and `systemctl`, in the way of `packages/lagrange_host/test/loop_host_lane_gate_test.exs`; then S4 as a local play in `packages/lagrange_host/test/loop_host_filler_role_test.exs`. S1 is red on the base, which has no `lagrange-filler`. Then add the script, slice, timer and defaults of design D1 and D2. Oracle: an order that puts the whole proof first fails S1. {tokens: 45000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-filler -- skip the running-unit check; the second run of S1 starts a second unit.
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-filler -- ignore `filler.waited`; S2's third case starts a unit.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-filler -- skip the running-unit check
  Caught-by: packages/lagrange_host/test/loop_host_filler_test.exs -- a run while the warm unit lives starts nothing (not run in the lane, operator mode)

## 2. Preemption (target: claim wait beyond the pause 0 s at the median)

- [x] 2.1 After 1.1, write `deployment/FR-1590/S1` to `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_filler_test.exs`, then add the freeze, stop and second judgement of design D3 to `lagrange-lane-gate` and the thaw to `lagrange-filler`. Oracle: freezing on a seat refusal fails S3. {after: 1.1} {tokens: 35000}
  Fault-injection plan: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- freeze in place of stop on a memory reason; S2 stays refused.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- freeze in place of stop on a memory reason
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_filler_test.exs -- short memory stops the filler's unit (not run in the lane, operator mode)

## 3. Gates and measurement

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate fill-a-check-hosts-idle-capacity-at-low-weight --strict` and one 178 lane gate with the `:local_play` tier. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
- [ ] 3.2 {needs: host 178} One week after 178 converges with 2.1, record MEASURED in design.md the daily CPU busy share, the filler jobs run per kind and the median extra claim wait. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
