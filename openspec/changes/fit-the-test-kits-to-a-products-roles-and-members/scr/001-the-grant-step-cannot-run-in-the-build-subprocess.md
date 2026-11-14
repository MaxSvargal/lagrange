# SCR-001: the product's grant step cannot run inside the template build's subprocess

Status: accepted

Recommended: accept D2 as built - the kit's `Database` runs the grant step after the build, and the kernel's tasks stay as they are.

Covers: openspec/changes/fit-the-test-kits-to-a-products-roles-and-members/tasks.md#1.2

## Trigger

Signature: contradiction
Criterion: design D2 of `fit-the-test-kits-to-a-products-roles-and-members`; task 1.2
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

> `Template.build/3` passes `LAGRANGE_TEST_DB_OWNER` and
> `LAGRANGE_TEST_DB_USER`. `lagrange.db.roles` creates both (the owner
> with `LOGIN`, since migrations connect as it); `lagrange.migrate` runs
> as the owner; `lagrange.db.own` keeps ownership with the owner and, when
> the two differ, runs the product's grant step [...] A product whose
> production grants differ names a grant function in the same config
> (`grants: {Module, :function}`), and the build calls it instead.

## Why the loop cannot satisfy it

The template build is a `mix do lagrange.db.roles + lagrange.migrate +
lagrange.db.own` subprocess run in the kernel package's directory, with
its own build path. The product's modules are not compiled there, so a
`grants: {Module, :function}` the product names cannot be called from
`lagrange.db.own`. `lagrange_test_kit` does not depend on the kernel, so
the kit cannot hand the function to the kernel either.

## Fault layer

Plan

The requirement (`testing/FR-1182`) and its scenarios hold; only the
place D2 puts the grant step cannot run the product's function.

## Proposed replacement

> `Template.build/3` given `[owner: o, app: a]` sets
> `LAGRANGE_TEST_DB_USER` to the owner, so `lagrange.db.roles`,
> `lagrange.migrate` and `lagrange.db.own` all run as the owner and leave
> it owning every table and sequence; the tasks themselves are unchanged.
> `LagrangeTestKit.Database.open/3` with `roles:` creates both roles
> (`LOGIN NOBYPASSRLS`), builds the template as the owner, then, as the
> superuser in the product's own VM, calls `grants: {Module, :function}`
> with the database URL, the owner and the app role, or else
> `LagrangeTestKit.Database.grant/3`: `SELECT, INSERT, UPDATE, DELETE` on
> tables, `USAGE, SELECT` on sequences and `ALTER DEFAULT PRIVILEGES FOR
> ROLE owner` to the app role.

## Behavior change?

**NO**

The owner owns every table and sequence, the app role holds only the
grant step's privileges, the suite connects as the app role, and a
product's `grants:` function replaces the default, as D2 says. Only the
module that runs the grant step differs. `testing/FR-1182` S1 to S3 pass
as written.

## Blast radius

contained
Capabilities affected: testing

## Downstream regeneration required

- [ ] contract.yaml
- [ ] specs/testing/spec.md
- [ ] tasks.md (task 1.2 names `mix lagrange.db.roles` and `mix lagrange.db.own`, which need no change)
- [ ] tests for testing/FR-1182

## Alternatives considered

- Compile the product into the build subprocess (run it from the
  product's directory). Rejected: the build would compile the whole
  product before migrating, and the template's name would have to cover
  the product's code.
- Pass the grant SQL as text through an environment variable. Rejected:
  a product's grant step is code, not one SQL string, and the kit would
  hold a second copy of the default grants.

Also noted for task 1.3: cleanup run as the app role fails on
`permission denied for table` (the app role holds no `TRUNCATE`) before
it reaches `must be owner of sequence`; the oracle's fault is caught all
the same.

## Decision

By: person (standing permission 13, owner 2026-11-14)
Date: 2026-11-14
Rationale: behavior is unchanged and FR-1182 S1 to S3 pass as written; the grant step runs where product modules load.
