## 1. The floor of a local gate

- [x] 1.1 Hold a whole gate off the host until its memory floor is free, set by the role {tier: deep}
  - Verify: deployment/FR-12303/S1 deployment/FR-12303/S2 deployment/FR-12303/S3
  - Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- `room_here` without the floor of a whole gate
  - Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- a whole gate waits for its own memory floor, a small command does not
