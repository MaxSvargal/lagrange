## 1. Keep a seat's build on its own deps

- [x] 1.1 Write `deployment/FR-12276/S1` first in `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`, then relink the build in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_files_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2974 -- the link is found and not moved
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_files_test.exs:313 -- the run names no moved link
