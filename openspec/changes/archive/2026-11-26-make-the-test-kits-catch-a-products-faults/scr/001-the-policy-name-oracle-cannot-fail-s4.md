# SCR-001: task 2.1's oracle cannot fail testing/FR-304/S4 once platform/FR-248 finds every checked table

Status: accepted

Recommended: accept; keep S4 and add a tenant table that no checked resource owns, which the leaking read joins, so the policy name is what finds it.

Covers: openspec/changes/make-the-test-kits-catch-a-products-faults/tasks.md#2.1

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-304/S4`
Iterations affected: 1 (land/kit-1123, task 2.1, carried from loop 765c2128)
Cost to date on this criterion: $0.00

## Current text

> 2.1 ... write `testing/FR-304/S4` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs`; verify it passes; oracle: a hard-coded `lagrange_tenant` finds no table in S4 and the leaking read is not proven under row-level security.

## Why the loop cannot satisfy it

S4 passes on `land/kit-1123`. The oracle was run there on 2026-11-23: the
tenant-table query was given `"lagrange_tenant"` in place of the configured
policy (`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:241`),
and S4 still passed (3 of 3 in the file). The query also takes every table
of a checked resource that carries any policy
(`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:21-22`),
the rule `platform/FR-248` added on `main` after this change was written,
which the loop kept when it merged `main` into its branch. S4's only tenant
table, `kit_named_rows`, is the table of the checked `KitTest.NamedLeaky`,
so it is found whatever the policy name is. The S4 fixture therefore cannot
tell the configured name from the default.

## Fault layer

Plan

The code reads the name (`tenant_isolation.ex:71`, `tenant_isolation.ex:241`)
and S4's requirement holds. The task's oracle assumes the policy name is the
only way a table is found, which stopped being true with `platform/FR-248`.
Making it hold needs a fixture the task does not name.

## Proposed replacement

> 2.1 ... write `testing/FR-304/S4` in `packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs` over `kit_named_rows` and a join table `kit_named_tags` that carries the `tenant_isolation` policy and belongs to no checked resource, which `KitTest.NamedLeaky`'s leaking read joins; verify it passes; oracle: a hard-coded `lagrange_tenant` leaves `kit_named_tags` without row-level security and the leaking read is not proven under it.

## Behavior change?

**NO**

The helper's behaviour is unchanged. Only the task's fixture and its oracle
change, so that S4 fails when the configured name is ignored.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] tasks.md (task 2.1's text, by a person)
- [ ] tests for `testing/FR-304/S4` (the join table and the join in the fixture)

## Alternatives considered

- Use the defaults test (`packages/lagrange_resource/test/lagrange/resource/row_level_security_kit_defaults_test.exs`) as 2.1's oracle. Rejected: it catches a wrong default, not a configured name that is ignored.
- Drop the checked-table branch of the query. Rejected: `platform/FR-248` needs it for a product that opted out of the platform's policy.

## Decision

Options:

- A. Accept: keep `testing/FR-304/S4` and give it a tenant table that no checked resource owns, so the configured policy name is what finds it (recommended).
- B. Take the defaults test as 2.1's oracle (rejected above: it catches a wrong default, not an ignored name).
- C. Drop the checked-table branch of the query (rejected above: `platform/FR-248` needs it).

By: person
Date: 2026-11-26
Rationale: option A, as recommended, decided by the orchestrator under the owner's standing order of 2026-11-25 ("apply the recommended option of each open question as the owner's decision"). As built on main, S4 checks the domain `KitTest.RawLeaking` with `policy: "tenant_isolation"` and asserts that `kit_named_rows`, which no checked resource names, runs with row-level security on (`packages/lagrange_test_kit/test/lagrange_test_kit/tenant_isolation_row_level_security_test.exs:66`); a hard-coded `lagrange_tenant` leaves that table unfound, which is task 2.1's recorded Caught-by. Task 2.1's text is rewritten to that fixture. No behaviour changes.
