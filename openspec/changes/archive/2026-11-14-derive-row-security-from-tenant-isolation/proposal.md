## Why

`platform/FR-078` promises a derived row-level security policy on the table
of every resource that declares tenant content or tenant isolation. The
platform derives it from `tenant_content` alone:
`Lagrange.Resource.Transformers.RowLevelSecurity` reads the section's `key`,
and `Lagrange.Platform.RowLevelSecurity.tables/0` lists the tables of
`Lagrange.Tenancy.Content.resources/0`. A product resource isolated by Ash
attribute multitenancy gets no policy unless it declares `tenant_content`,
and declaring it also commits the table to the platform's removal and export
when an organization leaves (`tenancy/FR-016`, `tenancy/FR-031`).

RESHER change `151-move-onto-lagrange-platform` (SCR-007, variant A,
accepted 2026-11-13) replaces its own database barrier with the platform's
and stops here: no RESHER company resource declares `tenant_content`, and
what is erased when a company leaves is a decision about customer data, not
about the barrier.

## What Changes

- The transformer derives the policy from `multitenancy strategy: :attribute`
  too, on the multitenancy attribute, for a resource that declares no
  `tenant_content`. A resource that declares `isolated?(false)` gets none
  from its multitenancy.
- A resource whose `tenant_content` key and multitenancy attribute name
  different attributes fails to compile, naming both.
- `Lagrange.Platform.RowLevelSecurity.tables/0` lists every table carrying
  the derived policy among the configured domains, so the switch, the
  coverage check (`testing/FR-304`), `mix lagrange.rls` and the test kit
  cover the new tables.
- SCR-001: a product opts out with one config key and a resource with one
  declaration carrying a reason; the derived policy becomes a restrictive
  policy beside a base that admits only where no other permissive policy
  does, so it can only narrow a product's own barrier; the switch turned off
  leaves a table with a policy the platform does not own enforced and names
  it; the test kit also enforces the checked resources' own policies.
- New requirement `platform/FR-248`; `platform/FR-078` is unchanged.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: `platform/FR-248` (attribute multitenancy carries the derived
  policy).

## Impact

- `lagrange_resource`: the row-level security transformer, its SQL, the
  `row_level_security` section and its verifier, and a compile-time check of
  the key; tests.
- `lagrange_kernel`: `Lagrange.Platform.RowLevelSecurity.tables/0` and
  `disable/2`, `mix lagrange.rls`; a test
  fixture resource with attribute multitenancy and no `tenant_content`, and
  its test migration.
- `lagrange_gen`: an organization-scoped generated resource carries the
  policy from its next `mix ash.codegen`.
- Platform tables: every table with the derived policy gets one regenerated
  migration, marked `@contraction`, replacing the permissive policy with the
  composed one (design D8, D11). No platform resource gains a policy: every
  one on attribute multitenancy already declares `tenant_content`.
- `lagrange_test_kit`: `LagrangeTestKit.TenantIsolation`'s table discovery.
- Products: the next `mix ash.codegen` writes a migration creating the
  policy on each table on attribute multitenancy that has none. Enforcement
  stays off until the product turns the switch on (`platform/FR-078/S2`).

## Consumers

- RESHER: `lib/resher/tenancy/row_level_security.ex` derives the same policy
  today from attribute multitenancy on `tenant_id` (its `tenancy/FR-003`);
  change 151, task 3.4 drops it for the platform's.
- Axonn, Reelsberry and generated products: every resource on attribute
  multitenancy gets the second barrier without a `tenant_content`
  declaration.

Cost: one more source of the key in an existing transformer, one compile-time
comparison, and a domain walk in `tables/0`.
Escape hatch: `config :lagrange_resource, tenant_policy_from_multitenancy: false` for a product, `row_level_security derive?(false)` with a reason for one resource (SCR-001), or `isolated?(false)` for a table with no tenant rows.

## Non-Goals

- The read path outside a transaction: `read-a-tenant-table-in-its-tenants-transaction`.
- What declaring `tenant_content` commits a product to:
  `key-the-tenancy-and-entry-rules-products-rely-on`.
- A policy for a resource isolated only by an Ash policy through a
  relationship (`run.tenant_id`): there is no column of its own to put a
  policy on, and such a resource declares `tenant_content` today.
- Turning enforcement on for any product, or changing the policy's SQL.

## Assumptions

- A resource on attribute multitenancy with `global?(true)` gets the policy
  too, as the platform's billing tables, which declare `tenant_content`, have
  it today; its tenant-less reads go through the system repo
  (`platform/FR-078/S5`).
- A resource without the `Lagrange.Resource` extension gets no policy, as
  today. A history resource another extension generates (`ash_paper_trail`
  versions) needs the extension to get one; design, Risks.
