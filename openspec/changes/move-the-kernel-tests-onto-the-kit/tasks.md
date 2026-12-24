## 1. Measure the base
- [ ] 1.1 {no-behavior: measurement; no logic} On the base commit, run each package's full suite three times on the CI host and `mix gatehouse.mutate` over the resource modules its tests name; write the per-package seconds, flakes and survivors into this task line. {tokens: 15000} {tier: standard}
  Verify: the numbers are in this line and match `mix gatehouse.durations` for the base.

## 2. `lagrange_kernel`

- [ ] 2.1 Replace `authorize?: false` and the hand-threaded tenant in the 224 calls of 89 test files of `packages/lagrange_kernel/test` with one `LagrangeTestKit.Scope` per test (`testing/FR-1266`) and the refusal matches with `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`). Keep each call a policy forbids on purpose, with a comment naming why. Verify the package suite passes with the same test count. {after: 1.1} {tier: mechanical} {tokens: 60000}
  Fault-injection plan: one policy of 8 domains: `Lagrange.Accounts`, `Lagrange.Tenancy`, `Lagrange.Operators`, `Lagrange.Verification`, `Lagrange.Metering`, `Lagrange.Integrations`, `Lagrange.Webhooks`, `Lagrange.Outbox` removed: a moved test that now goes through policies fails, where the base test with `authorize?: false` passed.
- [ ] 2.2 For each hand test of `packages/lagrange_kernel/test` whose assertions `mix lagrange_test_kit.inventory` shows a derived example makes, delete it when `mix gatehouse.mutate` over its resource leaves no more survivors without it; keep it otherwise. List the deleted and kept files with their survivor counts in this task line. {after: 2.1} {tier: mechanical} {tokens: 50000}
  Fault-injection plan: delete a hand test that checks a custom change no derivation covers: `mix gatehouse.mutate` shows a new survivor in that change and the test is restored.

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.migration_report --base BASE` for each package on the CI host, `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each is green and paste the report's total rows (lines, tests, seconds, flakes, survivors, base against tip) into this task line. {tokens: 15000} {tier: standard}
