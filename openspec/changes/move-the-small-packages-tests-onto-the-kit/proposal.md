## Why

Owner direction of 2026-11-30 (translated): "Yes, write specs for every package where it pays off and makes practical sense", after the question whether the platform's own tests should move onto the declarative test kit and derived tests. Owner direction of 2026-11-29 (translated): "New tests must be more compact and above all faster, or on the same level of performance and reliability of checks. I need metrics before and after."

`run-the-platform-domains-under-their-laws` turns on the derived suites and laws of each platform domain and deletes nothing. The hand-written tests of `lagrange_observability`, `lagrange_storage`, `lagrange_model_access`, `lagrange_payments` still set up actors and tenants by hand and repeat what the derived suites now check. MEASURED 2026-11-30 on Lagrange main c5bd47342e (`git grep` over each package's `test/`):

| Package | Domains | Resources | Test files | Test lines | `authorize?: false` | `tenant:` | `Application.put_env` |
|---|---|---|---|---|---|---|---|
| `lagrange_observability` | `Lagrange.Observability` (`packages/lagrange_observability/lib/lagrange/observability/observability.ex`) | 10 | 24 | 2337 | 64 in 17 files | 0 | 0 |
| `lagrange_storage` | `Lagrange.Assets` and `Lagrange.Assets.Host` (`packages/lagrange_storage/lib/lagrange/assets.ex`) | 10 | 23 | 4020 | 0 in 0 files | 8 | 0 |
| `lagrange_model_access` | `Lagrange.ModelAccess` (`packages/lagrange_model_access/lib/lagrange/model_access/model_access.ex`) | 5 | 120 | 18490 | 23 in 13 files | 19 | 2 |
| `lagrange_payments` | no domain; provider settings swapped by `Application.put_env` in tests | 0 | 18 | 3022 | 0 in 0 files | 0 | 27 |

- `packages/lagrange_observability/test/promoted/specify_code_with_contracts_and_examples/ensures_recording_test.exs:61` reads with `authorize?: false`
- `packages/lagrange_model_access/test/promoted/configure_agents_from_the_admin/profiles_publish_test.exs:19` and `:22` write with `authorize?: false`
- `packages/lagrange_storage/test/lagrange/assets/materialization_test.exs:59` threads the tenant by hand
- `packages/lagrange_payments/test/providers/yookassa_test.exs` calls `Application.put_env/3` 10 times and `packages/lagrange_payments/test/providers/stripe_test.exs` 4 times, so those modules cannot run async

It follows the pilot `move-the-billing-tests-onto-the-kit` and uses its method; its numbers decide whether this change lands.

## What Changes

- **One scope per test instead of `authorize?: false` and a threaded tenant.** Each hand test of `lagrange_observability`, `lagrange_storage`, `lagrange_model_access`, `lagrange_payments` that reads or writes a resource states its actor and tenant once through `LagrangeTestKit.Scope` (`testing/FR-1266`), so a call goes through the resource's policies as a product's would. A call that must skip policies (a fixture the policy itself forbids) keeps `authorize?: false` with a one-line comment naming why.
- **Refusals through the kit's pair.** `assert {:error, %Ash.Error.Forbidden{}} = ...` and its variants become `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`).
- **A hand test the derived suites cover is deleted, only when nothing is lost.** For each hand test whose assertions `mix lagrange_test_kit.inventory` shows a derived example already makes (`testing/FR-1268`), the test is deleted when `mix gatehouse.mutate` over the resource it checks leaves no more survivors without it, and kept otherwise. An assertion moved into a kit is counted as moved, not removed (`verification/FR-1401`).
- **`lagrange_payments`: provider settings through the kit's ports.** The `Application.put_env/3` swaps in the provider tests become port settings of `LagrangeTestKit.Ports` (`packages/lagrange_test_kit/lib/lagrange_test_kit/ports.ex:6`) set per test, so the modules can run `async: true`; the goldens under `packages/lagrange_payments/test/golden/` keep their bytes.
- **Measured before and after.** The change lands only on a green `mix gatehouse.migration_report --base` (`testing/FR-1623`) for each package: no file slower by more than 5 percent on the CI host, no flake in three runs, no more surviving mutants. The tasks run on the `{tier: mechanical}` model (`coding-loop/FR-1952`).

## Non-Goals

- Any change under `lib/`: a test that shows a wrong behaviour while moving gets a separate draft, and the test keeps today's assertion.
- New derivations: a check no derived example makes stays hand-written.
- Raising a duration, flake or mutation ceiling to make the report green.

## Consumers

- Lagrange: `packages/lagrange_observability/test/test_helper.exs`, `packages/lagrange_storage/test/test_helper.exs`, `packages/lagrange_model_access/test/test_helper.exs`, `packages/lagrange_payments/test/test_helper.exs` and the test files listed in the table move; the derived suites of `run-the-platform-domains-under-their-laws` are what replace the deleted tests.

Cost: test edits only; one migration report per package.
Escape hatch: a test the report shows slower or weaker is restored from its base and stays hand-written; the change lands with the rest.

## Impact

- Apps: `lagrange_observability`, `lagrange_storage`, `lagrange_model_access`, `lagrange_payments` (tests only).
