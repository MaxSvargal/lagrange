## 1. The handover

- [x] 1.1 Write `deployment/FR-1937/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_handover_test.exs` with a fake `sudo` and a homes root (`LAGRANGE_LANE_GATE_HOMES`); S1 is red on the base, which refuses. Then add the handover to `lagrange-lane-gate` before its arguments are parsed. Verify S1 and S2.
  Verified: `loop_host_lane_gate_handover_test.exs` 2 passed. On 217, `/home/loop` gives `loopers` search (ACL `group:loopers:--x`) and the settings file is 0644, so a person in `loopers` reads it without a listing of the loop home.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- replace the handover's `exec sudo -n -u "$o" -H -- "$0" "$@"` with `:`; S1 fails, the gate refuses.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_handover_test.exs:39 -- `deployment/FR-1937/S1`.
