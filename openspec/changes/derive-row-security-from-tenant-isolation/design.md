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

### D6. A product opts out with `config :lagrange_resource, tenant_policy_from_multitenancy: false` (SCR-001)

The key defaults to `true`. Set to `false`, the transformer derives nothing
from attribute multitenancy: a resource whose policy would come from its
multitenancy alone gets neither the statements nor the change and
preparation. A resource that declares `tenant_content` keeps its policy from
the key, as `platform/FR-078` promised before this change. The key is read
at compile time, through `Lagrange.Config`, so a product that changes it
recompiles (`mix compile --force`).

The scope is narrower than SCR-001's "every resource" on purpose: the
platform's own resources compile inside the product with the product's
config. Opting them out too would strip the statements from resources whose
tables the platform's own migrations already gave the policy, so the
product's `mix lagrange.rls --check` would report every platform table's
policy as an orphan, and the switch would no longer cover them. Every
platform resource on attribute multitenancy declares `tenant_content`, so the
narrower scope opts out exactly the product's tables.

- Alternative: one key per OTP app. Rejected: a resource names no OTP app
  reliably, and the product has one barrier policy for all its tables.

### D7. A resource opts out with `row_level_security derive?(false)` and a reason (SCR-001)

```elixir
row_level_security do
  derive?(false)
  reason("the product keeps its own tenant_isolation policy on tenant_id")
end
```

A new section of `Lagrange.Resource`, `row_level_security`, with `derive?`
(default `true`) and `reason`. `derive?(false)` drops the derived statements,
change and preparation whatever their source (multitenancy or
`tenant_content`). The verifier `Lagrange.Resource.Verifiers.RowLevelSecurity`
fails compilation when `derive?(false)` has no reason or a blank one, naming
the resource and the missing `reason`, as `tenant_isolation` does for
`isolated?(false)`. It is not `isolated?(false)`: the table still holds one
tenant's rows, and every check reading the isolation declaration keeps
reading the truth.

### D8. The derived policy is RESTRICTIVE, beside a base that admits only where nothing else does (SCR-001)

The derived policy is two policies, each one `custom_statements` entry so
each `execute` holds one statement (`deployment/FR-383`):

```sql
CREATE POLICY lagrange_tenant ON "t" AS RESTRICTIVE
  USING ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)
  WITH CHECK ("tenant_id" = NULLIF(current_setting('lagrange.tenant', true), '')::uuid)

CREATE POLICY lagrange_tenant_base ON "t"
  USING (NOT EXISTS (SELECT 1 FROM pg_catalog.pg_policy p
    WHERE p.polrelid = '"t"'::regclass AND p.polpermissive
      AND p.polname <> 'lagrange_tenant_base'))
  WITH CHECK (<the same>)
```

PostgreSQL admits a row when any permissive policy admits it and every
restrictive one does. A restrictive policy alone admits nothing, so the
permissive base supplies the "any": it is true exactly when no other
permissive policy exists on the table. Alone, the table admits base AND
tenant, the current tenant's rows (S8). Beside a product's permissive policy
P the base is false, and the table admits P AND tenant, never more than P
(S7). A product's restrictive policy only narrows further.

The base reads the catalog, not the resource: the subquery has no column of
the row, so PostgreSQL runs it once per statement as an init plan, an index
lookup on `pg_policy`. The `'"t"'::regclass` literal is stored as the
table's oid, so a rename keeps it. `pg_policy` is readable by every role.

- Alternative (SCR-001's sketch): emit the base `USING (true)` only on a
  resource that declares no other policy among its own `custom_statements`.
  Rejected: a product's barrier often comes from a hand-written migration or
  from another extension's transformer, which the platform's transformer
  cannot see or may run before; the base would then sit beside the product's
  policy as `true OR P`, and S7's first query would return tenant A's row.
- Alternative: keep the policy permissive and ask products for a
  restrictive barrier. Rejected by SCR-001.

### D9. The switch turned off leaves a table with a policy the platform does not own

`Lagrange.Resource.RowLevelSecurity.policies/0` names the platform's own,
`lagrange_tenant` and `lagrange_tenant_base`. `disable/2`, which `apply/1`
runs with the switch off from `mix lagrange.migrate` and
`Lagrange.Platform.Release.migrate/0`, and which `mix lagrange.rls --disable`
runs, first reads `pg_policies` for the tables that carry any other policy,
keeps their flags, and logs a warning naming each:
`row-level security kept on "t": it carries a policy the platform does not own`.
`mix lagrange.rls --disable` prints the kept tables too. `enable/2` is
unchanged: on a table with a product's policy it can only narrow (D8).

### D10. The test kit finds a tenant table by any policy on a checked resource's table

`LagrangeTestKit.TenantIsolation` enforces the tables carrying
`lagrange_tenant`, and also the table of every resource it checks that
carries any policy. An opted-out product's tables carry only the product's
own, and the proof still runs with row-level security on them.

### D11. The platform's regenerated migrations are contractions

`mix ash.codegen` writes, per platform table, `DROP POLICY IF EXISTS
lagrange_tenant` (the old statement's `down`) and the two new `CREATE
POLICY` statements. On an existing table `deployment/FR-383/S2` and `S3` read
them as unclassifiable, which is right: they change who may read existing
rows. Each regenerated migration declares `@contraction true`, registered
with `Module.register_attribute/3`. With the switch off, the default, no
table enforces either policy, so no serving release reads a row differently
while it runs. A product that keeps the derived policy gets the same
migration from its next codegen and marks it the same way; the usage rules
say so.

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
- [A product still carries its own policy] -> the derived policy is
  restrictive and its base yields to the product's (D8), so the table admits
  no more than the product's policy does; or the product opts out (D6, D7).
- [The base's catalog lookup costs a query per statement] -> one init plan,
  an index lookup on `pg_policy`, only while row-level security is enabled.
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
| `Lagrange.Resource.RowLevelSecurity.statements/3` | Changed (D8): the same predicate and key type rule, created `AS RESTRICTIVE`; `base_statements/1` beside it. |
| `Lagrange.Resource.TenantOwned` | Unchanged: it already sets both on `tenant_id`, which D2 accepts. |
| `Lagrange.Resource.Verifiers.TenantContent` | The model for D2's verifier; D2 sits beside it, not inside, because it reads multitenancy too. |
| `Ash.Resource.Info.multitenancy_strategy/1`, `multitenancy_attribute/1` | Read in the transformer and the verifier. |
| `Resher.Tenancy.RowLevelSecurity` (RESHER) | The product that derives the same policy from attribute multitenancy today; its `ENABLE` and `FORCE` statements are not taken, since the switch owns enforcement. |
| `LagrangeTestKit.TenantIsolation` | Extended (D10): it also reads the checked resources' tables with any policy. |
| `LagrangeTestKit.RowLevelSecurity` | Unchanged: it alters the tables it is given. |
| `Lagrange.Resource.Verifiers.TenantIsolation` | The model for D7's reason check. |
| `Lagrange.Platform.MigrationClassifier` | Unchanged: D11 marks the regenerated migrations `@contraction` instead of widening `deployment/FR-383`. |
