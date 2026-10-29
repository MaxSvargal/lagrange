## Why

Three changes archived on 2026-10-29 left row-level security half wired:

- `testing/FR-304/S3` says the test kit's isolation helper runs with
  row-level security on. The tenancy lane was cut before
  `LagrangeTestKit.TenantIsolation.assert_isolated/2` existed, so the helper
  never turned it on, and the test keyed S3 exercised the enforcing helper
  instead.
- `Lagrange.Tenancy.ExportRun` and `ExportDownload` carry a policy but are
  read with no tenant: by id, by token hash, by expiry. With the switch on,
  every one of those reads finds nothing, and the export can neither run,
  resume, be downloaded nor be swept.
- An atomic update or destroy with no hooks runs outside a transaction, so
  the tenant its action recorded is never set and, with the switch on, the
  write finds no row.
- No CHANGELOG names the tenant data export or the switch.

Depends on: none. The three archived changes are on main.

## What Changes

- `assert_isolated/2` enables row-level security on every table carrying
  the `lagrange_tenant` policy in its resources' repos. Each action must
  reach its own tenant's row with the policies binding the role, and must
  not reach the other tenant's row with the role exempt, so a leak through
  Ash or raw SQL is named as it would leak with the switch off.
- The export's records read through the system repo and write through the
  platform repo with the row's own tenant set.
- An atomic write outside a transaction gets one, so the tenant is set.
- Unreleased CHANGELOG entries in `lagrange_platform` and
  `lagrange_test_kit`; the kit's usage rules say to call the helper from a
  test that is not `async`.

## Non-Goals

- New requirements: `testing/FR-304/S3` and `platform/FR-078/S5` already say
  what this delivers.
- A real `BYPASSRLS` role in the suites: no test role may `CREATE ROLE` in
  the platform suite, so the system role is stood in for by an unforced
  owner, as `platform/FR-078/S5` already does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. Implements `testing/FR-304/S3` and `platform/FR-078/S5` as written.

## Impact

`packages/lagrange_test_kit/lib/lagrange_test_kit/tenant_isolation.ex` and
its fixtures; `Lagrange.Tenancy.ExportRun`, `ExportDownload`, `Export.repo/2`
and `Changes.SetRowTenant`; `Lagrange.Resource.RowLevelSecurity.put_atomic/2`
and `Changes.SetTenantSetting`.

## Consumers

- axonn and Reelsberry: their `assert_isolated/2` test must not be `async`
  once they have tenant tables; nothing else changes until they turn the
  switch on.
