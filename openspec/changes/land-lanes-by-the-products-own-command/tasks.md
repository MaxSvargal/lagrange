## 1. Land lanes by the command the repository has

- [ ] 1.1 Write `coding-loop/FR-12438/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then land all lanes of a pass as one batch in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs test/lagrange/loop/steward_backlog_test.exs` is green.
- [ ] 1.2 Write `coding-loop/FR-12438/S4` first in `packages/lagrange_host/test/loop_host_mix_test.exs`, then let `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix` run the landing commands on the host. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_mix_test.exs` is green on Linux.
