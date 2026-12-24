## 1. The task and the step

- [ ] 1.1 Write `testing/FR-1542/S1` and `S2` first in `packages/lagrange_test_kit/test/mix/tasks/lagrange_test_kit.kits_test.exs` over the fixture kits of `test/support/kits.ex`; then add `mix lagrange_test_kit.kits` over `LagrangeTestKit.Kit.check/1` with the `kits: :gate` setting. Verify the test file. {tokens: 30000} {tier: standard}
  Fault-injection plan: the task prints the findings and exits 0 under `kits: :gate`.
  Caught-by plan: `lagrange_test_kit.kits_test.exs` S2.
- [ ] 1.2 Add the `kits` step to the checks lane in `ops/lib/gates.ex` with gate mode on for the workspace. Verify `mix gatehouse.step kits` on the tree exits 0. {tokens: 15000}
  Fault-injection plan: drop the `mutant` of one law of `Lagrange.Resource.TestKit.Kit`.
  Caught-by plan: `mix gatehouse.step kits` exits non-zero naming the law.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `openspec validate run-the-kits-check-in-the-gate --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 5000} {tier: standard}
