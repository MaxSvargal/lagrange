## 1. The revert action

- [ ] 1.1 Write `coding-loop/FR-2010/S1`, `S2` and `coding-loop/FR-2011/S1`, `S2` first in `packages/lagrange_loop/test/lagrange/loop/revert_red_main_test.exs` (a scratch repository, an injected queue, a culprit search stub and a policy file with `repair` and `revert` entries); every scenario is red on the base, which has no `revert` action. Then add the action `revert` to `packages/lagrange_loop/lib/lagrange/loop/steward/policy.ex`, its callback in `packages/lagrange_loop/lib/lagrange/loop/steward/actions.ex` and its host implementation in `packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex`. Verify the new file passes. Oracle: a revert pushed for two culprits fails S2 of `coding-loop/FR-2010`. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- the revert pushed with two culprits named
  Caught-by: packages/lagrange_loop/test/lagrange/loop/revert_red_main_test.exs -- "coding-loop/FR-2010/S2 no single culprit reverts nothing"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/host_actions.ex -- a red revert reverted again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/revert_red_main_test.exs -- "coding-loop/FR-2011/S1 a red revert is not reverted"

## 2. Gates

- [ ] 2.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate revert-a-red-mains-culprit-when-its-repairs-run-out --strict`. Verify each exits 0. {after: 1.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
