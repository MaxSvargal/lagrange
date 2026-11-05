# SCR-002: `accounts/FR-063/S1` is graded in the web kit, not where the contract places it

Recommended: A, move the row to `test/lagrange_web/auth/binding_journal_test.exs` in `lagrange_web_kit`: the test exists, is tagged and grades the same behaviour.

Status: decided
Decision: option A (owner, 2026-11-05); see `## Decision`.

## Trigger

Signature: contradiction
Criterion: `accounts/FR-063/S1`
Iterations affected: 1 (task 3.2)
Cost to date on this criterion: $0.00

## Current text

The contract row:

> - id: accounts/FR-063/S1
>   test: test/lagrange/accounts/sign_in_journal_test.exs
>   app: lagrange_kernel

## Why the loop cannot satisfy it

The binding is told where the web layer writes it
(`LagrangeWeb.TenantSession.bind/2`, reached through
`OrganizationController`). Only a request through the router shows both
the start and the end event, so the test that grades S1 is
`lagrange_web_kit` `test/lagrange_web/auth/binding_journal_test.exs`
(design of this change, "accounts/FR-063/S1 is keyed in
lagrange_web_kit"). The kernel has no router; a kernel test would have
to call the web kit, which the package edges forbid.

## Fault layer

Contract

## Proposed replacement

Either of two, for the owner to choose:

A. Move the row: `test: test/lagrange_web/auth/binding_journal_test.exs`,
`app: lagrange_web_kit`. The test exists and is tagged.

B. Keep the row and add a kernel test that drives
`Lagrange.Accounts.Telemetry` through `Binding` directly for the
sign-out, switch and refusal ends, leaving the router path to the web
kit test as an extra.

## Behavior change?

**NO**

Either answer grades the same behaviour; A moves a path, B adds a test.

## Blast radius

This change's `contract.yaml` only.

## Downstream regeneration required

`openspec/specs/obligations.lock` at archive, which reads the row.

## Decision

Decided 2026-11-05: option A (owner, 2026-11-05). The row moves to
`test: test/lagrange_web/auth/binding_journal_test.exs`,
`app: lagrange_web_kit`, written in `proposed/contract.yaml` for
re-approval, since `contract.yaml` is read-only to the lane. The test
exists and is keyed (task 3.2). The obligation lock reads the row at
archive.
