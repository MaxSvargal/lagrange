# SCR-001: A tenant has rows the cleanup cannot reach

Status: accepted

Recommended: a) one `cleanup:` login with the product's own statements, and a sweep of a killed run.

## Trigger

Signature: missing-criterion
Criterion: `testing/FR-2190`
Iterations affected: RESHER change 207, task 4.3 (loop 42fbed20), seven turns that each only read a new pin
Cost to date on this criterion: one loop slot of four, held since 2026-12-11

## Current text

> `delete_tenant!/2` and the world sweep SHALL delete a tenant's own row from the
> table `tenant_table:` names

## Why the loop cannot satisfy it

A product keeps rows of a tenant in tables without a tenant column (an identity its
user row names), and append-only logs whose trigger refuses a delete. The cleanup
runs as the repo's role and reaches neither. A killed run leaves its tenants in a
database several nodes share, and the kit has no sweep for them that is safe there.

## Fault layer

Spec

## Proposed replacement

a) Add: "With `cleanup: [username:, password:, rows:]`, `delete_tenant!/2` SHALL
   run as that superuser past triggers and foreign keys, in one transaction, after
   each statement of `rows:`, whose `$1` is the tenant ids.
   `sweep_tenants!/1` SHALL delete every tenant of a test database so, SHALL answer
   `:busy` and delete nothing while another run that swept is alive, and SHALL
   refuse a database whose name holds no `test`." New scenarios S3 (rows without a
   tenant column and an append-only log go with their tenant) and S4 (a killed run's
   tenants are swept, but not while a run that swept is alive)
   (`test/examples/tenant_cleanup_test.exs`).
b) Leave the text; each product keeps a cleanup module of its own.

## Behavior change?

**NO**

Without `cleanup:` nothing changes. Already in lane lgturns-1224 by the owner's order
of 2026-12-24.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tag the tests in `tenant_cleanup_test.exs` with `testing/FR-2190/S3` and S4 (they key the requirement until then)

## Alternatives considered

A list of link columns (`identity_id`) covers one hop only; a token's subject and a
version's source id need a statement anyway, so statements cover both.

## Decision

By: orchestrator, under grant 12 of 2026-11-13 (contained)
Date: 2026-12-24
Rationale: Option a). The login serves a test database only and deletes only tenants the test made; a product that names no login keeps the present behaviour.
