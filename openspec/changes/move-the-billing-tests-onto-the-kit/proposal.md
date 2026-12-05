## Why

Owner direction of 2026-11-30 (translated): "Yes, write specs for every package where it pays off and makes practical sense", after the question whether the platform's own tests should move onto the declarative test kit and derived tests. Owner direction of 2026-11-29 (translated): "New tests must be more compact and above all faster, or on the same level of performance and reliability of checks. I need metrics before and after."

`run-the-platform-domains-under-their-laws` turns on the derived suites and laws of each platform domain and deletes nothing. The hand-written tests of `lagrange_billing` still set up actors and tenants by hand and repeat what the derived suites now check. MEASURED 2026-11-30 on Lagrange main c5bd47342e (`git grep` over each package's `test/`):

| Package | Domains | Resources | Test files | Test lines | `authorize?: false` | `tenant:` | `Application.put_env` |
|---|---|---|---|---|---|---|---|
| `lagrange_billing` | `Lagrange.Billing` (`packages/lagrange_billing/lib/lagrange/billing/billing.ex`) | 21 | 13 | 1378 | 19 in 7 files | 31 | 0 |

- `packages/lagrange_billing/test/promoted/bill_tenants_for_plans_and_tokens/period_totals_test.exs:17` calls `Lagrange.Metering.period_totals/4` with `authorize?: false`
- `packages/lagrange_billing/test/promoted/bill_tenants_for_plans_and_tokens/support/billing.exs:29` and `:59` build fixtures with `authorize?: false`
- `packages/lagrange_billing/test/promoted/bill_tenants_for_plans_and_tokens/period_totals_test.exs:25` threads `tenant` through the test context

This is the pilot: the smallest package with a domain, so the method and the numbers are proven on 13 files before the large packages move. The other four package changes depend on it and copy its method; if the report shows no gain here, they are dropped instead.

## What Changes

- **One scope per test instead of `authorize?: false` and a threaded tenant.** Each hand test of `lagrange_billing` that reads or writes a resource states its actor and tenant once through `LagrangeTestKit.Scope` (`testing/FR-1266`), so a call goes through the resource's policies as a product's would. A call that must skip policies (a fixture the policy itself forbids) keeps `authorize?: false` with a one-line comment naming why.
- **Refusals through the kit's pair.** `assert {:error, %Ash.Error.Forbidden{}} = ...` and its variants become `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`).
- **A hand test the derived suites cover is deleted, only when nothing is lost.** For each hand test whose assertions `mix lagrange_test_kit.inventory` shows a derived example already makes (`testing/FR-1268`), the test is deleted when `mix gatehouse.mutate` over the resource it checks leaves no more survivors without it, and kept otherwise. An assertion moved into a kit is counted as moved, not removed (`verification/FR-1401`).
- **Measured before and after.** The change lands only on a green `mix gatehouse.migration_report --base` (`testing/FR-1623`) for each package: no file slower by more than 5 percent on the CI host, no flake in three runs, no more surviving mutants. The tasks run on the `{tier: mechanical}` model (`coding-loop/FR-1952`).

## Non-Goals

- Any change under `lib/`: a test that shows a wrong behaviour while moving gets a separate draft, and the test keeps today's assertion.
- New derivations: a check no derived example makes stays hand-written.
- Raising a duration, flake or mutation ceiling to make the report green.

## Consumers

- Lagrange: `packages/lagrange_billing/test/test_helper.exs` and the test files listed in the table move; the derived suites of `run-the-platform-domains-under-their-laws` are what replace the deleted tests.

Cost: test edits only; one migration report per package.
Escape hatch: a test the report shows slower or weaker is restored from its base and stays hand-written; the change lands with the rest.

## Impact

- Apps: `lagrange_billing` (tests only).
