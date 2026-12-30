## 1. The memory of a cut run

- [ ] 1.1 Write `deployment/FR-12307/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs`, then count a cut run at the fallback of its gate at least in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_gate_anon_test.exs` is green on a machine with Ansible.
