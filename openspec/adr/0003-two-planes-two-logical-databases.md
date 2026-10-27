# ADR 0003: Two planes, two logical databases, and no tenant schemas

- **Status:** accepted
- **Date:** 2026-09-01
- **Produced by:** `remediate-architecture-review`, design decision D2
- **Applies to:** `Axonn.Repo`, `Lagrange.Tenancy.Tenant`, `Lagrange.Tenancy.SchemaRollout`,
  `Lagrange.Tenancy.TenantRolloutState`, `Lagrange.Tenancy.Changes.SetSchemaName`,
  `Lagrange.Tenancy.Changes.DropTenantSchema`, `Axonn.Workers.RolloutWorker`,
  `Lagrange.Tenancy.TenancyReconciler`, `Axonn.Sandbox.DataStore`
- **Supersedes:** the placement decision in Spec Kit's `002-tenancy`
  (`FR-005`, `FR-023a`–`FR-023d`, `SC-010`) and `017-FR-052`

## Context

`002-tenancy` specified schema-per-tenant, and the machinery was built in full:
a `SchemaRollout` resource with per-tenant `TenantRolloutState` rows, one
`RolloutWorker` Oban job per tenant, `Repo.all_tenants/0` fanning structural
migrations across every schema, a reconciler pass on a 15-minute timer, and a
`DROP SCHEMA … CASCADE` offboarding path with a verified-absence check.

**Nothing production ever moved into a tenant schema.** Every `Axonn.*` resource
sits in the platform database's `public` schema. `priv/repo/tenant_migrations/`
holds exactly one migration — `20260815181737_add_test_tenant_notes.exs` — and
its only resource is `Axonn.TestSupport.TenantNote` under `test/support/`, which exists
to prove the routing works. It is the sole `strategy(:context)` resource in the
repository; the two production resources that declare multitenancy at all
(`Axonn.Design.Reference`, `Axonn.Design.Variant`) both declare
`strategy(:attribute)`.

The codebase had already reached the opposite conclusion in prose without ever
writing it down as a decision. `Lagrange.Metering.ConsumptionRecord`,
`Lagrange.ModelAccess.Credential` and `Lagrange.Accounts` each carry a moduledoc
explaining why *that* resource must not be schema-placed, and each has a
`placement_test.exs` asserting it. The stated reason is the same one every time:
offboarding drops the schema, and billing, identity and authorization evidence
must outlive the tenant that generated it — `Lagrange.Metering.Changes.DeidentifyTenantRecords`
and `Lagrange.Accounts.Changes.WithdrawTenantMemberships` exist precisely because
those records are kept and scrubbed rather than destroyed.

So the rule was being enforced resource by resource, as an exception argued
three times, while the machinery for the general case ran on a timer against
zero production tables. The fan-out was also actively wrong: `Repo.all_tenants/0`
selects `"tenant_" || id` from every row in `tenants` with no state filter, so a
stranded or offboarding tenant whose schema is gone fails the migration pass for
the whole fleet.

Separately, tenant *application* data was never in the platform database at all.
`Axonn.Sandbox.DataStore` gives each sandbox its own logical database and its
own login role, with `REVOKE ALL … FROM PUBLIC` on both the database and its
`public` schema — a boundary PostgreSQL enforces against a credential the tenant's
own code can read (`FR-019`, `013-FR-009`). That is a strictly stronger isolation
than a schema in a shared database, and it already exists.

## Decision

**There are two planes and two kinds of logical database, and neither uses
PostgreSQL schemas to separate tenants.**

1. **Platform plane — one logical database.** Every `Axonn.*` resource lives in
   the platform database's `public` schema. Tenant isolation there is
   **attribute multitenancy plus policies**: a `tenant_id` attribute, an
   `Ash.Policy.Authorizer` block, and `Lagrange.Scope` carrying the actor. This is
   the Ash-recommended default and the one the codebase already converged on.
2. **Tenant application plane — one logical database per sandbox.** Provisioned,
   credentialed and destroyed by `Axonn.Sandbox.DataStore`. The platform holds
   no tenant application tables and issues no credential that reaches its own
   database.

The platform database SHALL NOT contain per-tenant schemas, and no platform
resource may adopt `strategy(:context)`. The evidence-preservation reasons
recorded in the three resource moduledocs become **the rule**, not exceptions to
one; the `placement_test.exs` files stay, because a rule with no test is a
comment.

The rule binds platform resources. `Axonn.TestSupport.TenantNote` and its
`priv/repo/tenant_migrations` entry are a fixture, not a platform resource, and
their fate follows the tests that use them rather than this decision: once
nothing asserts on a tenant schema, the fixture has no subject and goes with the
assertions.

The retirement runs in **two stages**, and the order is load-bearing:

- **Stage 1 (code).** Remove `RolloutWorker`, the schema half of
  `TenancyReconciler`, the `Repo.all_tenants/0` fan-out, `SetSchemaName` and
  `DropTenantSchema`, and the two rollout resources. The reconciler keeps its
  lifecycle-state half (`tenancy/FR-002`), and that half must filter by state —
  one stranded tenant must not fail the fleet's pass, which is the defect the
  unfiltered fan-out had.
- **Stage 2 (schema).** One destructive migration dropping `schema_rollouts`,
  `tenant_rollout_states`, `tenants.schema_name`, and the leftover `tenant_*`
  fixture schemas, with a real `down`.

Stage 1 is a `git revert` if it is wrong. Stage 2 is not, which is why this ADR
is written before it runs rather than after.

## Consequences

**Offboarding stops being a delete and becomes a scrub.** With no schema to
drop, `finalize_offboarding` and `discard_stranded` lose their DDL step
entirely. `DeidentifyTenantRecords` and `WithdrawTenantMemberships` were already
the substance of both actions; they become the whole of them.
`tenancy/FR-001/S2` is the assertion that no `DROP SCHEMA` runs and that
metering, identity and authorization rows survive.

**A tenant is a row, and only a row.** `Tenant` drops `schema_name` and declares
`multitenancy: strategy: none` — it is the platform-plane registry of tenants
and cannot be scoped by the thing it defines. Provisioning becomes an insert
with no DDL (`tenancy/FR-001/S1`), which also removes the failure mode where a
row and a schema disagree about whether a tenant exists.

**Structural change to platform tables becomes one migration, not a fan-out.**
`AshPostgres`'s ordinary `mix ash.codegen` path applies to `public` once. The
per-tenant status, independent retry and partial-failure tolerance that
`SchemaRollout` modelled were real requirements *of a fan-out*; with no fan-out
there is nothing for them to be about.

**Isolation is enforced by policy rather than by the database engine in the
platform plane.** This is a genuine trade: a missing `tenant_id` filter is a
cross-tenant read, where a wrong schema name would have been an error. The
mitigation is that policies are declared on the resource and tested, and that
the data with the highest consequence for a leak — tenant application data —
is in the plane where PostgreSQL *does* enforce it, by role and database.

**~414 lines of resource, worker and change code and one 15-minute timer go
away**, along with the reconciler pass that had been reconciling nothing.

## What would trigger revisiting this

- **A tenant-scoped table the platform itself must own** — one whose row volume
  or query shape makes an attribute filter impractical rather than merely
  unenforced. Partitioning by `tenant_id` is the cheaper answer than schemas and
  should be tried first; it keeps one migration path.
- **A compliance requirement for engine-level separation of platform data.** If
  a tenant's contract requires that no query *can* cross the boundary rather
  than that none does, the answer is a separate platform database per tenant —
  the `DataStore` shape — not a schema in the shared one. Schemas share a
  connection, a role and a catalog, and were never that boundary.
- **`Axonn.Sandbox.DataStore` ceasing to be how tenant applications get storage.**
  The second half of this decision rests on it. If tenant application data ever
  lands in the platform database, both planes collapse into one and the
  placement question is open again.
