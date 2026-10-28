## Why

Three places in the framework still describe axonn instead of what the
framework does. The model guard tells an operator to set
`AXONN_DELEGATED_DRIVER` and `AXONN_TENANT_STORAGE_ROOT`, which only axonn's
config reads, so a Reelsberry operator sets a variable nothing reads.
`artifact.recorded` is a listed webhook event type, but
`Lagrange.Engine.EventCatalogue.outward/1` has no clause for it, so a
subscriber never receives it, against `webhooks/FR-002`. The engine's
surface baseline still carries eight rows for `Axonn.Agents.*` modules that
no longer exist, and the gate never notices a row whose module is gone.

Depends on: none.

## What Changes

- The guard (`guard.ex:10,190,203,216,225`) and `model_access/cli/driver.ex:11`
  name the config keys they read: `config :lagrange_platform,
  Lagrange.Storage.Filesystem, root:` and `config :lagrange_engine,
  Lagrange.Engine.Roles.Model, delegated_driver:`. The stale `022 FR-005,
  D35` citations go.
- `outward/1` gains the `:artifact_recorded` clause, mapping to
  `"artifact.recorded"`.
- The eight `unused Axonn.Agents.*` rows leave `packages/lagrange_engine/surface.baseline`.
- `package_surface` reports a baseline row whose module no longer compiles.

## Non-Goals

- Renaming env vars (`own-names-by-their-reader`).
- Making `package_surface` blocking.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None. The webhook fix brings the code to `webhooks/FR-002` as written.

## Impact

`packages/lagrange_engine/lib/lagrange/engine/roles/model/guard.ex`,
`packages/lagrange_engine/lib/lagrange/engine/event_catalogue.ex`,
`packages/lagrange_model_access/lib/lagrange/model_access/cli/driver.ex`,
`packages/lagrange_engine/surface.baseline`,
`packages/gatehouse/lib/gatehouse/package_surface.ex`.
