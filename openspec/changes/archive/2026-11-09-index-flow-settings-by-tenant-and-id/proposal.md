## Why

A product's tenant purge reads `engine_flow_settings` by
`[tenant_id, id]`. The table has no index on that pair, so the read
scans the table. Axonn's `TenantContentTest` fails on it.

## What Changes

- `Lagrange.Engine.FlowSettings` declares an index on `[tenant_id, id]`,
  and a migration creates it.

## Non-Goals

- Changing isolation, policies or the settings versions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: adds `engine/FR-604`.

## Impact

- `packages/lagrange_engine`: the `FlowSettings` resource, one migration
  and its snapshot.

## Consumers

- axonn: `packages/lagrange_engine/lib/lagrange/engine/flow_settings.ex`; a tenant purge
  reads `engine_flow_settings` by `[tenant_id, id]` and gets the index.
  Cost: none.
  Escape hatch: none needed; the index only adds a read path.
- Reelsberry, RESHER: no read by that pair today.
  Cost: none.
  Escape hatch: none needed.
