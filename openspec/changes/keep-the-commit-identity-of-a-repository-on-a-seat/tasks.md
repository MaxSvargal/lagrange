## 1. The identity (`deployment/FR-12274`)

- [x] 1.1 Send no git variable to the seat (`deployment/FR-12274/S1`). {tokens: 5000} {tier: standard}
  Verify: `packages/lagrange_host/test/loop_host_mix_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the author goes as `GIT_AUTHOR_NAME` again
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "a repository with its own identity keeps it on the seat, beside the settings there"
- [x] 1.2 Give the command the sender's identity (`deployment/FR-12274/S2`). {tokens: 5000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix-seat -- the sender's name is not written
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- "a command that commits on the seat moves HEAD here to its commit"
