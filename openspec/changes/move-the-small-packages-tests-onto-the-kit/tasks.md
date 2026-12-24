## 1. Measure the base
- [ ] 1.1 {no-behavior: measurement; no logic} On the base commit, run each package's full suite three times on the CI host and `mix gatehouse.mutate` over the resource modules its tests name; write the per-package seconds, flakes and survivors into this task line. {tokens: 15000} {tier: standard}
  Verify: the numbers are in this line and match `mix gatehouse.durations` for the base.

## 2. `lagrange_observability`

- [ ] 2.1 Replace `authorize?: false` and the hand-threaded tenant in the 64 calls of 17 test files of `packages/lagrange_observability/test` with one `LagrangeTestKit.Scope` per test (`testing/FR-1266`) and the refusal matches with `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`). Keep each call a policy forbids on purpose, with a comment naming why. Verify the package suite passes with the same test count. {after: 1.1} {tier: mechanical} {tokens: 60000}
  Fault-injection plan: one policy of `Lagrange.Observability` removed: a moved test that now goes through policies fails, where the base test with `authorize?: false` passed.
- [ ] 2.2 For each hand test of `packages/lagrange_observability/test` whose assertions `mix lagrange_test_kit.inventory` shows a derived example makes, delete it when `mix gatehouse.mutate` over its resource leaves no more survivors without it; keep it otherwise. List the deleted and kept files with their survivor counts in this task line. {after: 2.1} {tier: mechanical} {tokens: 50000}
  Fault-injection plan: delete a hand test that checks a custom change no derivation covers: `mix gatehouse.mutate` shows a new survivor in that change and the test is restored.

## 3. `lagrange_storage`

- [ ] 3.1 Replace the hand-threaded `tenant:` of the 7 calls in 6 test files of `packages/lagrange_storage/test` (read 2026-11-30 with `git grep -c "tenant:"`; no call there says `authorize?: false`) with one `LagrangeTestKit.Scope` per test (`testing/FR-1266`) and the refusal matches with `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`). Keep each call a policy forbids on purpose, with a comment naming why. Verify the package suite passes with the same test count. {after: 1.1} {tier: mechanical} {tokens: 60000}
  Fault-injection plan: the tenant of one moved call taken from another test's scope: the cross-tenant test fails, where the base test with its own `tenant:` passed.
- [ ] 3.2 For each hand test of `packages/lagrange_storage/test` whose assertions `mix lagrange_test_kit.inventory` shows a derived example makes, delete it when `mix gatehouse.mutate` over its resource leaves no more survivors without it; keep it otherwise. List the deleted and kept files with their survivor counts in this task line. {after: 3.1} {tier: mechanical} {tokens: 50000}
  Fault-injection plan: delete a hand test that checks a custom change no derivation covers: `mix gatehouse.mutate` shows a new survivor in that change and the test is restored.

## 4. `lagrange_model_access`

- [ ] 4.1 Replace `authorize?: false` and the hand-threaded tenant in the 23 calls of 13 test files of `packages/lagrange_model_access/test` with one `LagrangeTestKit.Scope` per test (`testing/FR-1266`) and the refusal matches with `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`). Keep each call a policy forbids on purpose, with a comment naming why. Verify the package suite passes with the same test count. {after: 1.1} {tier: mechanical} {tokens: 60000}
  Fault-injection plan: one policy of `Lagrange.ModelAccess` removed: a moved test that now goes through policies fails, where the base test with `authorize?: false` passed.
- [ ] 4.2 For each hand test of `packages/lagrange_model_access/test` whose assertions `mix lagrange_test_kit.inventory` shows a derived example makes, delete it when `mix gatehouse.mutate` over its resource leaves no more survivors without it; keep it otherwise. List the deleted and kept files with their survivor counts in this task line. {after: 4.1} {tier: mechanical} {tokens: 50000}
  Fault-injection plan: delete a hand test that checks a custom change no derivation covers: `mix gatehouse.mutate` shows a new survivor in that change and the test is restored.

## 5. `lagrange_payments`

- [ ] 5.1 Move the `Application.put_env/3` swaps of `packages/lagrange_payments/test/providers/yookassa_test.exs` and `packages/lagrange_payments/test/providers/stripe_test.exs` to per-test port settings of `LagrangeTestKit.Ports` and set the modules `async: true`. Verify the package suite passes three times on the CI host, the goldens under `packages/lagrange_payments/test/golden/` are unchanged, and the report of the Gates task shows no slower file. {after: 1.1} {tier: mechanical} {tokens: 30000}
  Fault-injection plan: packages/lagrange_payments/lib -- the provider reads its setting once at compile time: the per-test port setting has no effect and the provider tests fail.

## 6. Gates

- [ ] 6.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.migration_report --base BASE` for each package on the CI host, `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each is green and paste the report's total rows (lines, tests, seconds, flakes, survivors, base against tip) into this task line. {tokens: 15000} {tier: standard}
