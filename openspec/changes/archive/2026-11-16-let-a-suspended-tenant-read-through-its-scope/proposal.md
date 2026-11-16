## Why

`Lagrange.Scope.for_tenant/2` returns `{:error, :tenant_suspended}` for a
suspended tenant (`platform/FR-004/S3`), so a product has no scope to read
that tenant's data with. RESHER requires the opposite for reads: a
suspended company keeps reading and exporting its data and only writes
are refused (RESHER `tenancy/FR-006`, scenario `tenancy/FR-006/S2`: under
a suspended tenant a read returns the data). RESHER change
`151-move-onto-lagrange-platform` moves its tenant resources onto
`Lagrange.Scope` and stops at that scenario: the only way through today is
`Lagrange.Scope.system_opts/1`, which drops the person's authorization and
is meant for the platform acting, not a member reading.

## What Changes

- `Lagrange.Scope.for_tenant/2`, `from_conn/2`, `from_session/2` and
  `from_job_args/2` take `access: :read | :write`, `:write` by default.
  With `:read` a suspended tenant gets a scope; the scope records its
  access and passes it to Ash in the context.
- `Lagrange.Resource` refuses a create, update or destroy action whose
  context carries a read-only scope, with an error naming the tenant and
  its state.
- `platform/FR-004` names the write scope; the new `platform/FR-246`
  states the read-only one.

## Consumers

- RESHER: `lib/resher/tenancy.ex` builds a read-only scope for a member of a suspended company (its `tenancy/FR-006/S2`, change 151, task 3.2).
- Axonn and Reelsberry: a suspended tenant's export or billing page that only reads.

Cost: one option on the scope constructors, one struct field, one global check in the resource kernel.
Escape hatch: a product that never passes `access: :read` keeps today's refusal; a system site keeps `system_opts/1`.

## Non-Goals

- No read access for a provisioning or offboarding tenant: offboarding
  tears the store down, and RESHER `tenancy/FR-006/S3` refuses reads of a
  closed tenant too.
- No change to the default: a caller that passes nothing gets exactly the
  scope it gets today.
- No product wording: the product maps the error to its own message.

## Capabilities

### Modified Capabilities

- `platform`: `platform/FR-004` (a write scope only for an active tenant)
  and the new `platform/FR-246` (a read-only scope on request).

## Impact

- `packages/lagrange_resource`: `Lagrange.Scope`, and a global change or
  validation in `Lagrange.Resource` for the write refusal.
- `packages/lagrange_kernel`: tests of `platform/FR-246`; the existing
  `platform/FR-004/S3` test keeps passing unchanged.
- Products: none until they pass the option. RESHER passes
  `access: :read` where a member reads (its change 151).
