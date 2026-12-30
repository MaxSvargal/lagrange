## 1. A red batch and the steward's mirrors

- [ ] 1.1 Write `coding-loop/FR-12464/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then narrow the next batch in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex` (design D1). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:339 -- a red naming no branch was not narrowed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:259 -- S1, the innocent lanes were refused
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:354 -- the remembered size was not used
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs:287 -- S2, the next landing held all three
- [ ] 1.2 Write `deployment/FR-12309/S1` in `packages/lagrange_host/test/loop_git_insteadof_test.exs`, then include the rewrites for the steward from `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml` (design D2). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_git_insteadof_test.exs --include local_play` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/steward.yml:30 -- the include took no account
  Caught-by: packages/lagrange_host/test/loop_git_insteadof_test.exs:125 -- S1, the url did not resolve to the mirror for the steward
