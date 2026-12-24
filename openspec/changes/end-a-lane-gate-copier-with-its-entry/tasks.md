## 1. The copier ends with its entry

- [ ] 1.1 Write `deployment/FR-562/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_copier_test.exs`, with the play and bundle helpers of `loop_host_lane_gate_hangup_test.exs`; both are red on the base, where the copier outlives a SIGKILLed entry. Then make `copy_log` in `roles/loop_host/files/lagrange-lane-gate` end when `kill -0 "$entry"` fails or its parent is no longer `$entry`. Oracle: a copier that checks only `kill -0` passes S1 but fails a variant where the entry pid is reused by a sleeping process. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_copier_test.exs` green, S1 red on the base.

## 2. The sweep

- [ ] 2.1 After 1.1, write `deployment/FR-563/S1` first in the same file; it is red on the base. Then add the sweep before `take_claim`, matched by uid, command, parent and the bundle pid of D2. Oracle: a sweep by command alone ends the live entry's copier and fails S1's last clause. {tokens: 30000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_copier_test.exs` green.

## 3. Document and record

- [ ] 3.1 Describe the copier's end and the sweep in the lane-gate part of `docs/agents/testing-runs.md`, a `packages/lagrange_host/CHANGELOG.md` entry, and add the 2026-11-23 figures of design.md, Evidence, to `docs/agents/measurements.md` as `MEASURED 2026-11-23`. Verify: both sections are there. {tokens: 6000} {no-behavior: documentation} {tier: standard}
