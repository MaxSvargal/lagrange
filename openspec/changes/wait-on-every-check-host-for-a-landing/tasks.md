## 1. A landing that waits on every check host

- [x] 1.1 Write `deployment/FR-12308/S1`, `S2` and `S3` first in `packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs`, then answer a landing with a ticket at once and let the ticket hold the lane checks back in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, and ask with `--wait` only where one check host is named in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_ticket_test.exs` is green on a machine with `flock`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:859 -- the first host is asked with --wait also when several check hosts are named
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs:460 -- a landing that waits on two hosts, the first short of load, starts on the second once it has room
- [x] 1.2 Write `deployment/FR-12308/S4` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, then count the time inside a check host in the wait for a seat, not in the wait for room here, in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` is green on a machine with `flock`.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix:325 -- the time inside a check host is counted in fallback()
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs:382 -- a run with no check host waits for room here and stops at its bound
