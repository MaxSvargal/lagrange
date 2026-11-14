## Why

Declaring `tenant_content` on a resource does three things at once today: it
derives the row-level security policy (`platform/FR-078`), it puts the
resource into the removal when an organization's offboarding is finalized
(`tenancy/FR-015`, `tenancy/FR-016`), and it puts the resource into the
organization's export (`tenancy/FR-031`, `tenancy/FR-033`). No requirement
says so in one place, and no test carries a scenario key of
`tenancy/FR-016`: the kernel's `content_declared_test.exs` and the
resource's `tenant_content_test.exs` prove parts of it under subject tags,
and nothing proves `tenancy/FR-016/S2` or `S4` at all. The build rule
("a `tenant_id`, `owner_ref` or `tenant_ref` column without a declaration
fails the build") holds only over the platform's own domains, through a
kernel test a product never runs.

RESHER change `151-move-onto-lagrange-platform` (SCR-007, variant A,
accepted 2026-11-13) takes the row policy from attribute multitenancy
(`derive-row-security-from-tenant-isolation`) and declares no
`tenant_content` yet. Which company data the platform erases and exports
when a company leaves is a decision about customer data that RESHER has to
make per resource, explicitly, and its suite has to prove it made it for
every company table.

## What Changes

- New requirement `tenancy/FR-035`: declaring `tenant_content` commits the
  resource to the platform's export and removal; attribute multitenancy
  alone does not. A new option, `offboarding :product` with an
  `offboarding_reason`, keeps a declared resource out of both while it keeps
  its derived policy and its parent fill. It cannot be combined with
  `kept`, `removed_with`, `export` or `export_reason`.
- New requirement `tenancy/FR-036`: `LagrangeTestKit.TenantContent`
  gives a product's suite one assertion that every resource with an
  organization column or attribute multitenancy declares `tenant_content`,
  and that every product-offboarded resource has a lifecycle participant
  implementing `purge/1`.
- `tenancy/FR-016` and `tenancy/FR-033` are modified to name the third
  treatment, and the build rule of `tenancy/FR-016` reaches a product
  through `tenancy/FR-036`.
- Every scenario of `tenancy/FR-016` and `tenancy/FR-033/S1` gets a test
  that carries its key.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `tenancy`: `tenancy/FR-035` (what declaring tenant content commits a
  product to), `tenancy/FR-036` (a product's suite holds its tenant
  resources to the declaration); `tenancy/FR-016` and `tenancy/FR-033`
  modified.

## Impact

- `lagrange_resource`: two options of the `tenant_content` section and the
  checks of the `TenantContent` verifier; tests.
- `lagrange_kernel`: `Lagrange.Tenancy.Content` leaves product-offboarded
  resources out of the removal's steps, and so out of `Lagrange.Tenancy.Purge`
  and `Lagrange.Tenancy.Export`; a test fixture resource that declares
  `offboarding :product`, and its test migration; keyed tests.
- `lagrange_test_kit`: the new `LagrangeTestKit.TenantContent` assertion
  and its test.
- `lagrange_engine`: a keyed test of `tenancy/FR-016/S2` and `S4` over its
  run, transcript event, stage and wall resources. No engine code changes.
- Platform resources: none changes. No platform resource declares the new
  option, so the removal's steps and the export are unchanged.
- Products: none must change. A product that calls the new assertion learns
  which tenant resources it has not decided.

## Consumers

- RESHER: `lib/resher/resource.ex` gives every company resource attribute
  multitenancy and no `tenant_content`; change 151 declares the section
  there, choosing per resource between the platform's offboarding and its
  own, and calls the assertion from its suite in place of its own triage
  (its change 151, task 1.4).
- Generated products: an organization-scoped resource from
  `LagrangeGen.Resources.Scoped` declares attribute multitenancy and no
  `tenant_content`, so its rows outlive an offboarded organization; the
  assertion names each such resource in the product's suite.

Cost: two options and two verifier clauses, one filter in the removal's
steps, one test kit module, and keys on tests that mostly exist.
Escape hatch: a product that does not call the assertion keeps today's
behavior; a resource keeps `offboarding :platform`, the default.

## Non-Goals

- The row policy's source: `derive-row-security-from-tenant-isolation`.
- Reads outside a transaction: `read-a-tenant-table-in-its-tenants-transaction`.
- RESHER's other entry gaps listed in its change 151 (`tenancy/FR-013`, a job
  and a page without a tenant, `accounts/FR-015`, `accounts/FR-018`, sessions
  ending on a password reset): each gets its own change once RESHER names
  the scenario it lacks.
- Running a product's own `purge/1` or export: the lifecycle already calls
  its participants (`platform/FR-013`).

## Assumptions

- `Lagrange.Tenancy.Content.resources/0` remains the one list both the
  removal's steps and the export read, so leaving a resource out of the
  steps leaves it out of the export.
- A product names its lifecycle participants through
  `Lagrange.Tenancy.Lifecycle.participants/0` (its definition's `tenancy`
  section or the app env), which the assertion reads at run time.
