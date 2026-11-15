# SCR-001: the derived tenant policy widens a product's own barrier, and the switch turned off disables that barrier

Status: accepted

Recommended: accept; add a documented per-product and per-resource opt-out, create the derived policy so it can only narrow, and let the disable paths leave a table that carries a product's own policy as it is.

<!-- Written by the agent that detected the problem. -->

## Trigger

Signature: contradiction
Criterion: `platform/FR-248`, `platform/FR-248/S3`, `platform/FR-078/S2`, `deployment/FR-383/S2`
Iterations affected: 0 (found by a product after the platform shipped the change)
Cost to date on this criterion: $0.00

## Current text

> A resource whose Ash multitenancy is the attribute strategy SHALL carry the
> policy of `platform/FR-078` on its multitenancy attribute, whether or not it
> declares `tenant_content`, unless it declares `isolated?(false)`.

> #### Scenario: opting out keeps the table without a policy {#platform/FR-248/S3}
> - **WHEN** a resource with attribute multitenancy declares `isolated?(false)` and no `tenant_content`
> - **THEN** no policy is derived for it, and the switch leaves its table alone

> Enforcement SHALL stay off until the product enables it with one config
> switch. (`platform/FR-078`)

Design D1, alternative 3: "products keep their own `custom_statements`
policy. Rejected: two permissive policies on one table combine with `OR`".
Proposal, Consumers: "Escape hatch: `isolated?(false)` on the resource, or
the switch left off."

## Evidence

MEASURED 2026-11-14 in the RESHER product on Lagrange `a2a819ae7`
(RESHER commit `6e963792`): after the platform bump, `mix ash.codegen
--check` drifted on 32 tables, the coverage check found the platform
policy missing in the database for the tables of
`Lagrange.Platform.RowLevelSecurity.tables/0`, every action issued one
more `set_config` query (a callback-transaction test and a LiveView mount
query budget went red), and a resource declaration test counted a fourth
custom statement. RESHER keeps its own barrier on those tables (policy
`tenant_isolation` on `tenant_id`, reading `app.tenant_id`) and now strips
all three platform additions with a transformer of its own
(`KeepOwnBarrier`). On the parent of the bump (`d08ae109`) every one of
those checks was green.

Read on `a2a819ae7`:

- `Lagrange.Resource.Transformers.RowLevelSecurity` adds, for every
  AshPostgres resource on attribute multitenancy, the
  `lagrange_tenant_policy` custom statement, the change
  `Lagrange.Resource.Changes.SetTenantSetting` and the preparation
  `Lagrange.Resource.Preparations.SetTenantSetting`. The only way out is
  `isolated?(false)`.
- `Lagrange.Resource.RowLevelSecurity.statements/3` writes
  `CREATE POLICY lagrange_tenant ON "t" USING (...) WITH CHECK (...)`, which
  PostgreSQL creates PERMISSIVE.
- `Lagrange.Platform.RowLevelSecurity.apply/1`, run by `mix
  lagrange.migrate` and by `Lagrange.Platform.Release.migrate/0`, and
  `mix lagrange.rls --disable` run `ALTER TABLE "t" NO FORCE ROW LEVEL
  SECURITY, DISABLE ROW LEVEL SECURITY` on every table of `tables/0`
  while the switch is off, the default.
- `Lagrange.Platform.MigrationClassifier` reads `CREATE POLICY` on a table
  the migration did not create as unclassifiable (`deployment/FR-383/S2`),
  so the migration the next `mix ash.codegen` writes for each existing
  product table is refused by `mix lagrange.migrations.check` unless it is
  marked `@contraction`.

## Why the loop cannot satisfy it

The requirement gives a product with its own tenant barrier no honest
way to keep it:

1. Permissive policies combine with `OR`. Beside the product's own
   permissive policy, the platform's admits every row whose tenant equals
   `lagrange.tenant` even when the product's setting names another tenant.
   The two settings diverge whenever a nested action with another tenant
   runs in the product's transaction (`put/2` sets `lagrange.tenant` at
   once inside an open transaction), and the table then shows both
   tenants' rows. `platform/FR-078` promises a policy that admits only the
   current tenant's rows; next to a second policy it widens access
   instead.
2. The switch left off, the default, is not an escape hatch: every
   migrate, every release migrate and `mix lagrange.rls --disable` turn
   row-level security off on the table, which is a table flag, so the
   product's own policy stops being enforced too.
3. `isolated?(false)` is a false declaration for a company table: it
   states the table holds no tenant's rows and needs a reason saying so.
   Using it as an opt-out would mislead every check that reads the
   isolation declaration.
4. Taking the platform policy on an existing table needs a migration the
   migration check refuses as written.

## Fault layer

Spec

`platform/FR-248` and design D1 assume every product drops its own
barrier for the platform's. That was RESHER's plan (change 151, task 3.4)
when the change was drafted; the requirement makes no room for a product
that keeps one, and the derived SQL and the switch were written for a
table with no other policy.

## Proposed replacement

`platform/FR-248`, first sentence and new sentences:

> A resource whose Ash multitenancy is the attribute strategy SHALL carry
> the policy of `platform/FR-078` on its multitenancy attribute, whether or
> not it declares `tenant_content`, unless it declares `isolated?(false)`
> or opts out of the platform policy. A product SHALL opt every resource
> out with one documented config key, and a resource SHALL opt out with
> one documented declaration that carries a reason; a declaration without
> a reason SHALL fail compilation. An opted-out resource SHALL carry
> neither the policy nor the change and preparation that set
> `lagrange.tenant`, and its table SHALL be left out of the tables the
> switch and the coverage check read. The derived policy SHALL be
> composed so that, beside any other policy on its table, it can only
> narrow the rows that policy admits; on a table with no other policy it
> SHALL admit exactly the current tenant's rows. Turning the switch off
> SHALL disable row-level security only on a table whose policies are all
> the platform's; a table that carries any other policy SHALL keep its
> row-level security flags, and the command SHALL name it.

New scenarios:

> #### Scenario: a product opts out {#platform/FR-248/S5}
> - **GIVEN** a product with the opt-out key set and a resource with attribute multitenancy on `tenant_id`
> - **WHEN** the resource is compiled, `mix ash.codegen --check` runs and one create action runs in a transaction
> - **THEN** the resource carries no `lagrange_tenant_policy` statement and no tenant-setting change or preparation, codegen reports no drift, the action issues no `set_config` query for `lagrange.tenant`, and `tables/0` omits the table

> #### Scenario: a resource opts out with a reason {#platform/FR-248/S6}
> - **WHEN** one resource declares the resource opt-out with a reason and another declares it without one
> - **THEN** the first compiles with no derived policy, change or preparation, and the second fails compilation naming the resource and the missing reason

> #### Scenario: beside a product policy it only narrows {#platform/FR-248/S7}
> - **GIVEN** a table with a product's own permissive policy on `tenant_id` reading `app.tenant_id`, the derived policy, row-level security enabled and forced, and one row of tenant A and one of tenant B
> - **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A and `app.tenant_id` set to B, and again with both set to A
> - **THEN** the first returns no row and the second returns only tenant A's row

> #### Scenario: alone it admits the current tenant {#platform/FR-248/S8}
> - **GIVEN** the table of S7 without the product's policy
> - **WHEN** a raw query selects every row in a transaction with `lagrange.tenant` set to A
> - **THEN** it returns only tenant A's row

> #### Scenario: the disable paths keep a product's barrier {#platform/FR-248/S9}
> - **GIVEN** the table of S7 and a table carrying only the derived policy, both with row-level security enabled and forced, and the switch off
> - **WHEN** `mix lagrange.rls --disable`, `mix lagrange.migrate` and the release migrate each run
> - **THEN** after each, the first table still has `relrowsecurity` and `relforcerowsecurity` true and the command's output names it, and the second has both false

`platform/FR-248/S3` stays. The opt-out key, the declaration and the
composition are the design's to name; one composition that meets S7 and
S8 is a RESTRICTIVE derived policy plus a permissive `USING (true)` base
policy emitted only on a table with no other policy the resource
declares.

## Target

A product that keeps its own barrier, measured on RESHER: 0 platform
statements stripped by product code (from 3 per resource, `KeepOwnBarrier`
removed); 0 extra `set_config` queries per action (from 1); 0 tables
whose own barrier a disable path turns off (from every table that takes
the platform policy; 32 drifted in codegen); 0 `@contraction` marks forced
by the platform policy.

## Behavior change?

**YES**

A product gains an opt-out; the derived SQL changes on every table that
carries it, so platform tables and products that took the policy get one
regenerated migration; the disable paths stop touching tables with a
second policy. A person decides.

## Blast radius

critical
Capabilities affected: platform, deployment, testing

## Downstream regeneration required

- [ ] contract.yaml (scenarios `platform/FR-248/S5` to `S9`)
- [ ] specs/platform/spec.md (`platform/FR-248` text and scenarios)
- [ ] tasks.md (regenerate: the opt-outs in `lagrange_resource`, the composed SQL in `Lagrange.Resource.RowLevelSecurity.statements/3`, `Lagrange.Platform.RowLevelSecurity.apply/1` and `disable/2` in `lagrange_kernel`, the regenerated platform migrations)
- [ ] tests for `platform/FR-248/S5` to `S9`, and `platform/FR-078/S2`, which today expects the switch off to leave every policy table unenforced
- [ ] `LagrangeTestKit.TenantIsolation`, which finds tenant tables by `policyname = 'lagrange_tenant'`: an opted-out product's tables need another source
- [ ] the migration that replaces a permissive policy with the composed one drops and recreates a policy on an existing table, which `deployment/FR-383/S3` reads as unclassifiable; the platform's own regeneration is a real contraction and is marked so

## Alternatives considered

- Products drop their own barrier for the platform's (design D1 as
  written): rejected for now. RESHER's barrier also carries its identity
  setting and its read-only callback transactions; moving them is RESHER's
  change 151 task 3.4 (b), not a precondition for running on the
  platform, and until then every product with a barrier gets two.
- `isolated?(false)` as the opt-out: rejected, it declares a company
  table holds no tenant's rows.
- Keep the policy permissive and make the product's policy RESTRICTIVE:
  rejected, it puts the platform's defect on every product and still
  leaves the disable paths turning both off.
- Leave the disable paths and document "turn the switch on": rejected, a
  product that has not chosen the platform barrier loses its own on its
  next deploy.

## Decision

By: person
Date: 2026-11-14
Rationale: accepted as recommended; the derived policy may only narrow a product's own barrier, a product or resource can opt out without declaring its table free of tenant data, and the disable paths leave a table with a product's own policy alone. The composition (a RESTRICTIVE policy plus a base policy only where the table has no other) is the design's to settle. Evidence: RESHER 6e963792 (KeepOwnBarrier). The orchestrator decided for the owner under standing permission 13 (full autonomy, granted in chat on 2026-11-14).
