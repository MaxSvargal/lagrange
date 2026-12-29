## 1. The shim (`deployment/FR-12273`)

- [ ] 1.1 Run `gatehouse.openspec.gate_export` in place (`deployment/FR-12273/S1`). {tokens: 5000} {tier: standard}
  Verify: `packages/lagrange_host/test/loop_host_mix_local_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the `gate_export` case is dropped
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "the gate export and a commit without code run here, a commit with code asks a seat"
- [ ] 1.2 Run `gatehouse.openspec.task_commit` in place while no code is staged (`deployment/FR-12273/S2`). {tokens: 5000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- a commit with code runs in place too
  Caught-by: packages/lagrange_host/test/loop_host_mix_local_test.exs -- "the gate export and a commit without code run here, a commit with code asks a seat"
