## Why

`engine/FR-445` promises products `Lagrange.Engine.Test.Case`, and axonn and
Reelsberry both use it, but its moduledoc says `tier: :internal`, so it is
absent from `packages/lagrange_engine/api.snapshot` and `gatehouse.api`
would let a rename break both products' suites without a `### Breaking`
entry.

Depends on: none.

## What Changes

- `Lagrange.Engine.Test.Case`, `Lagrange.Engine.Test.bind/2` and
  `Lagrange.Engine.Test.script/2` take the public tier.
- `api.snapshot` is regenerated with them.

## Non-Goals

- Publishing `Lagrange.Platform.TestRepo` or Lagrange's own test config;
  a product owns its repo (`register-the-product`).
- Changing the case template's behaviour.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

None; `engine/FR-445` already states the contract.

## Impact

`packages/lagrange_engine/lib/lagrange/test_kit/case.ex` and the engine
`api.snapshot`. The module compiles only under `Mix.env() == :test`; the
snapshot task must see it in that env.

## Consumers

- axonn: its pipeline tests `use Lagrange.Engine.Test.Case`.
- Reelsberry: `apps/reelsberry/test` uses it for its flows.

Cost: three rows in the api snapshot.
Escape hatch: a product writes its own case template over `bind/2`.
