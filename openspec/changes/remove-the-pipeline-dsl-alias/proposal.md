## Why

`merge-the-flow-dsls` made `Lagrange.Engine.Flow` the one DSL entry point and
kept `Lagrange.Engine.Pipeline.Dsl` for one pin as a shim that warns at
compile time, so the products' next pin bump compiles. Once axonn has moved
its callers (`use-the-one-flow-dsl`), the shim has no caller left.

Depends on: axonn's `use-the-one-flow-dsl` landing on the pin that carries
`merge-the-flow-dsls`.

## What Changes

- **BREAKING**: `Lagrange.Engine.Pipeline.Dsl` is removed; the engine
  CHANGELOG names it under `### Breaking`.
- `engine/FR-399/S4` says the old name no longer compiles.

## Non-Goals

- Removing `Lagrange.Engine.Pipeline.Dsl.Extension` or `Pipeline.Info`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-399/S4` says the old name no longer compiles.

## Impact

`packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl.ex`, its test,
the engine `api.snapshot`, `mix.exs` docs groups, `ops/contexts.exs` and
the CHANGELOG.

## Consumers

- axonn: none once `use-the-one-flow-dsl` lands.
- Reelsberry: none.

Cost: none. Escape hatch: none needed.
