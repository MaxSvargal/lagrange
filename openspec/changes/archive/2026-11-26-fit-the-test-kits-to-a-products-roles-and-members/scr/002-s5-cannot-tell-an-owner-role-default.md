# SCR-002: task 1.4 verifies the owner_role default on testing/FR-304/S5, which never needs an owner role

Status: proposed

Recommended: accept; verify the default on a table that is enabled but not forced and owned by `roles[:owner]`, which is the case the default exists for.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `testing/FR-304/S5`
Iterations affected: 0 (land/kit-1123, read before coding task 1.4)
Cost to date on this criterion: $0.00

## Current text

> 1.4 Default the row-level security helper's `owner_role:` to `roles[:owner]` once `make-the-test-kits-catch-a-products-faults` 2.1 has landed; verify its `testing/FR-304/S5` passes with only `roles:` set; oracle: no default fails S5 with `42501`.

## Why the loop cannot satisfy it

`testing/FR-304/S5` (in `make-the-test-kits-catch-a-products-faults`) gives
tenant tables "with row-level security enabled and forced" and expects the
helper to pass "and run no `ALTER TABLE`". The helper reads such a table as
`forced` and leaves it as it is
(`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex:32`
on `land/kit-1123`); `owner_role:` is read only for a table the run's role
does not own, when the run's role is a member of it (the `owner_role` mode, `tenant_isolation.ex:27-31`); S5's run role is a member of no owner. So S5
passes with or without the default, and the oracle cannot fail it. Without
an owner role, the case the default is for (enabled, not forced, owned by
another role) fails with the helper's own message naming `owner_role:`
(`tenant_isolation.ex:327-331`), not with `42501`: the `42501` of
`row_level_security_forced_test.exs:29` comes from always running
`ALTER TABLE`, which 2.2 already guards.

## Fault layer

Plan

The requirement (design D1, "the kit's `owner_role:` ... defaults to
`roles[:owner]`") is codeable; the task's verify step and oracle name a
scenario that cannot tell the default from its absence.

## Proposed replacement

> 1.4 Default the row-level security helper's `owner_role:` to `roles[:owner]` once `make-the-test-kits-catch-a-products-faults` 2.1 has landed; write a case beside `testing/FR-304/S5` in `packages/lagrange_test_kit/test/lagrange_test_kit/row_level_security_forced_test.exs` with a table enabled but not forced, owned by a role the run's role may take, and only `roles: [owner: that role]` configured; verify it and S5 pass; oracle: no default fails the case with the helper's message naming `owner_role:`.

## Behavior change?

**NO**

The default is what design D1 already says; only the task's check moves to
a case that exercises it.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] tasks.md (task 1.4's text, by a person)
- [ ] tests for the new case beside `testing/FR-304/S5`

## Alternatives considered

- Change S5 to an unforced table. Rejected: S5 proves the forced path a product's non-owner role runs, which must stay.
- Tick 1.4 on S5 as written. Rejected: its oracle cannot fail, so the tick would carry no evidence.

## Decision

By: orchestrator 2026-11-25 (owner's brief for lane kitfin-1125: take the option the SCR recommends)
Date: 2026-11-25
Rationale: accepted as recommended. Task 1.4 is verified on the case beside `testing/FR-304/S5`, "a table neither owned nor forced is altered as the owner that only roles: names", with only `roles:` configured; without the default it fails with the helper's message naming `owner_role:`. S5 still passes. Status left for a person.
