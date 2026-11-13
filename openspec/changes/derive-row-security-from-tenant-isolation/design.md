## Context

Read on `fe6b72b18`. `Lagrange.Resource.Transformers.RowLevelSecurity` runs
after `Lagrange.Resource.TenantOwned.Transformers.AddTenancy` and, for an
AshPostgres resource with a table and a `tenant_content` key, appends the
`lagrange_tenant_policy` custom statement (`Lagrange.Resource.RowLevelSecurity.statements/3`)
and the change and preparation that set `lagrange.tenant`. A resource
without the section gets nothing. `Lagrange.Platform.RowLevelSecurity.tables/0`
filters `Lagrange.Tenancy.Content.resources/0` to those carrying the
statement; `apply/1`, `status/1`, `coverage/1` and `mix lagrange.rls` all
start from it. `LagrangeTestKit.TenantIsolation` and
`LagrangeTestKit.RowLevelSecurity` find the tables from `pg_policies` and
need no change.

On the platform, the only resource on attribute multitenancy without
`tenant_content` is the generator's organization-scoped template
(`LagrangeGen.Resources.Scoped`); the three `TenantOwned` resources get both
on `tenant_id`, and `TenantNote` declares both. RESHER declares attribute
multitenancy on `tenant_id` and `isolated?(:by_check)` on every company
resource through `Resher.Resource`, and no `tenant_content`.

## Goals / Non-Goals

**Goals:** a product resource on attribute multitenancy carries the
platform's policy and is enforced by the switch, with no other declaration.

**Non-Goals:** the read path (`read-a-tenant-table-in-its-tenants-transaction`);
the meaning of `tenant_content` (`key-the-tenancy-and-entry-rules-products-rely-on`).

## Decisions

### D1. The key comes from the multitenancy attribute, else from `tenant_content`

The transformer takes the key from `multitenancy strategy: :attribute`'s
`attribute` when the resource declares it, and from `tenant_content`'s `key`
otherwise. Ash's attribute strategy is the column Ash itself filters every
tenant read by, so the policy repeats in the database the filter the
resource already runs.

- Alternative: derive from `tenant_isolation isolated?(true)`, the word
  SCR-007 uses. Rejected: RESHER and the platform's `TenantNote` declare
  `isolated?(:by_check)`, and an `isolated?(true)` resource may name its
  tenant through a relationship, which has no column of its own.
- Alternative: products declare `tenant_content` to get the policy.
  Rejected: that signs the table up for the platform's removal and export,
  which is the decision the sibling draft makes explicit.
- Alternative: products keep their own `custom_statements` policy. Rejected:
  two permissive policies on one table combine with `OR`, and `apply/1`
  enforces only tables carrying the platform's.

### D2. Two different tenant attributes fail the build

When a resource declares both and they name different attributes, a Spark
verifier in `lagrange_resource` fails compilation naming the resource and
both attributes. A policy on one column and an Ash filter on another would
hide rows Ash admits, or admit rows Ash hides; neither is a state to run
in. No platform resource has two today.

### D3. `isolated?(false)` opts out

A resource on attribute multitenancy that declares `isolated?(false)` with
its reason gets no policy from its multitenancy. It is the declaration the
platform already reads as "this table is not a tenant's", and it keeps a
reason. A `tenant_content` key still derives the policy as before.

### D4. `tables/0` walks the configured domains

`tables/0` lists the resources of `Lagrange.Config.ash_domains/0` and of
`:tenant_content_domains`, the set `Lagrange.Tenancy.Content` reads, that
carry the derived statement, instead of reading `Content.resources/0`. The
statement's presence stays the one test, so the transformer remains the
single place that decides which table has a policy.

### D5. `global?(true)` is included

A resource on attribute multitenancy with `global?(true)` gets the policy,
as the platform's billing tables with `tenant_content` do today. Its reads
without a tenant are system paths and use the system repo, which bypasses
row-level security (`platform/FR-078/S5`).

## Enforcement

- The transformer adds the statement at compile time, and `mix ash.codegen`
  writes it into the product's migrations.
- The verifier of D2 fails compilation.
- `testing/FR-304`'s coverage check and `mix lagrange.rls --check` name a
  migrated tenant table without its policy; the switch enforces what
  `tables/0` lists.

## Risks / Trade-offs

- [A product's first codegen writes many `CREATE POLICY` statements] ->
  each takes a short `ACCESS EXCLUSIVE` lock and copies no row; enforcement
  stays off until the product turns the switch on after its migrations.
- [A product still carries its own policy] -> two permissive policies `OR`
  together; RESHER drops its own in the same migration (its change 151, task
  3.4), and the proposal's Consumers names it.
- [A history resource another extension generates carries no
  `Lagrange.Resource`] -> it gets no policy and `tables/0` does not list it.
  A product adds the extension to the generated resource, as RESHER's
  `Resher.Tenancy.Extension` does for its own policy today.

## Migration Plan

Products regenerate migrations with `mix ash.codegen`, migrate, run their
suite under `LagrangeTestKit.RowLevelSecurity.enforced/3`, then turn the
switch on. Rollback: the generated migration's `down` drops the policy.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Lagrange.Resource.Transformers.RowLevelSecurity` | Extended: one more source of the key. |
| `Lagrange.Resource.RowLevelSecurity.statements/3` | Reused as is: the same policy SQL and key type rule. |
| `Lagrange.Resource.TenantOwned` | Unchanged: it already sets both on `tenant_id`, which D2 accepts. |
| `Lagrange.Resource.Verifiers.TenantContent` | The model for D2's verifier; D2 sits beside it, not inside, because it reads multitenancy too. |
| `Ash.Resource.Info.multitenancy_strategy/1`, `multitenancy_attribute/1` | Read in the transformer and the verifier. |
| `Resher.Tenancy.RowLevelSecurity` (RESHER) | The product that derives the same policy from attribute multitenancy today; its `ENABLE` and `FORCE` statements are not taken, since the switch owns enforcement. |
| `LagrangeTestKit.TenantIsolation`, `LagrangeTestKit.RowLevelSecurity` | Unchanged: they read `pg_policies`. |
