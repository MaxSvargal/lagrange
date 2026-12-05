## Why

Owner direction of 2026-11-30 (translated): "Yes, write specs for every package where it pays off and makes practical sense", after the question whether the platform's own tests should move onto the declarative test kit and derived tests. Owner direction of 2026-11-29 (translated): "New tests must be more compact and above all faster, or on the same level of performance and reliability of checks. I need metrics before and after."

`run-the-platform-domains-under-their-laws` turns on the derived suites and laws of each platform domain and deletes nothing. The hand-written tests of `lagrange_kernel` still set up actors and tenants by hand and repeat what the derived suites now check. MEASURED 2026-11-30 on Lagrange main c5bd47342e (`git grep` over each package's `test/`):

| Package | Domains | Resources | Test files | Test lines | `authorize?: false` | `tenant:` | `Application.put_env` |
|---|---|---|---|---|---|---|---|
| `lagrange_kernel` | 8 domains: `Lagrange.Accounts`, `Lagrange.Tenancy`, `Lagrange.Operators`, `Lagrange.Verification`, `Lagrange.Metering`, `Lagrange.Integrations`, `Lagrange.Webhooks`, `Lagrange.Outbox` (`packages/lagrange_kernel/lib/lagrange/accounts.ex`, `packages/lagrange_kernel/lib/lagrange/tenancy/tenancy.ex`, ...) | 126 | 243 | 32386 | 224 in 89 files | 148 | 5 |

- `packages/lagrange_kernel/test/promoted/resume_suspended_jobs_and_check_queues/resume_suspended_jobs_test.exs:21` threads the tenant by hand

It follows the pilot `move-the-billing-tests-onto-the-kit` and uses its method; its numbers decide whether this change lands.

## What Changes

- **One scope per test instead of `authorize?: false` and a threaded tenant.** Each hand test of `lagrange_kernel` that reads or writes a resource states its actor and tenant once through `LagrangeTestKit.Scope` (`testing/FR-1266`), so a call goes through the resource's policies as a product's would. A call that must skip policies (a fixture the policy itself forbids) keeps `authorize?: false` with a one-line comment naming why.
- **Refusals through the kit's pair.** `assert {:error, %Ash.Error.Forbidden{}} = ...` and its variants become `assert_forbidden/1` and `assert_invalid/2` (`testing/FR-1262`).
- **A hand test the derived suites cover is deleted, only when nothing is lost.** For each hand test whose assertions `mix lagrange_test_kit.inventory` shows a derived example already makes (`testing/FR-1268`), the test is deleted when `mix gatehouse.mutate` over the resource it checks leaves no more survivors without it, and kept otherwise. An assertion moved into a kit is counted as moved, not removed (`verification/FR-1401`).
- **Measured before and after.** The change lands only on a green `mix gatehouse.migration_report --base` (`testing/FR-1623`) for each package: no file slower by more than 5 percent on the CI host, no flake in three runs, no more surviving mutants. The tasks run on the `{tier: mechanical}` model (`coding-loop/FR-1952`).

## Non-Goals

- Any change under `lib/`: a test that shows a wrong behaviour while moving gets a separate draft, and the test keeps today's assertion.
- New derivations: a check no derived example makes stays hand-written.
- Raising a duration, flake or mutation ceiling to make the report green.

## Consumers

- Lagrange: `packages/lagrange_kernel/test/test_helper.exs` and the test files listed in the table move; the derived suites of `run-the-platform-domains-under-their-laws` are what replace the deleted tests.

Cost: test edits only; one migration report per package.
Escape hatch: a test the report shows slower or weaker is restored from its base and stays hand-written; the change lands with the rest.

## Impact

- Apps: `lagrange_kernel` (tests only).
