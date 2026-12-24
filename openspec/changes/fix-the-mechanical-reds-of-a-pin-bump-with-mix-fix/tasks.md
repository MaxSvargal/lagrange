## 1. Fixes

- [ ] 1.1 Write `verification/FR-9124/S1` in `packages/lagrange_engine/test/mix/tasks/flow_steps_fix_test.exs`, then add the fix task, ship it in `lagrange_engine`'s `gatehouse_fixes` env and make `flow_steps` expose the gone names. Verify line: the scenario passes beside the existing flow_steps tests. {after: none} {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_engine/lib/mix/tasks/lagrange.engine.flow_steps.ex -- write the names unsorted
  Caught-by: packages/lagrange_engine/test/mix/tasks/flow_steps_fix_test.exs -- six gone flows are listed
- [ ] 1.2 Write `verification/FR-9129/S1` to `S3` in `packages/gatehouse/test/gatehouse/tier_fix_test.exs`, then add `mix gatehouse.tier --fix` and `mix gatehouse.copies.fix`, shipped in `gatehouse`'s `gatehouse_fixes` env. Verify line: the three scenarios pass. {after: none} {tokens: 70000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/tier.ex -- write the count when it is higher than the ceiling
  Caught-by: packages/gatehouse/test/gatehouse/tier_fix_test.exs -- a count over the ceiling is not written
- [ ] 1.3 Write `verification/FR-9130/S1` in `packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_dry_run_test.exs`, then add the `fix` step before `precommit` in `finish/4`. Verify line: the scenario passes beside the existing dry-run tests. {after: 1.1, 1.2} {tokens: 40000} {tier: standard}
  Fault-injection: packages/lagrange_gen/lib/mix/tasks/lagrange.upgrade.ex -- put `fix` after `precommit`
  Caught-by: packages/lagrange_gen/test/mix/tasks/lagrange_upgrade_dry_run_test.exs -- the upgrade's precommit starts after the fix

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `openspec validate fix-the-mechanical-reds-of-a-pin-bump-with-mix-fix --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.3} {tokens: 10000} {tier: standard}
