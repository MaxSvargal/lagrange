## Why

`Lagrange.Engine.Pipeline.Dsl` (`pipeline/dsl.ex`) and `Lagrange.Engine.Flow`
(`flow.ex`) load the same three Spark extensions; `Flow` adds only
`Lagrange.Engine.Flow.Observability`, whose `observability` section is
optional. A product author picks between two entry points that differ by one
optional section, and `usage-rules.md:8-12` has to explain the difference.
Callers of `use Lagrange.Engine.Pipeline.Dsl`: Lagrange 20 in 18 files (15 `.ex`/`.exs`, the starter template
`priv/templates/starter/lib/__app__/summarize.ex.eex` and two usage-rules pages), axonn 12 in 11 files,
Reelsberry none in code (its `.claude/skills/lagrange-framework/references/` copy mentions it).

Depends on: none.

## What Changes

- `Lagrange.Engine.Flow` is the one entry point. It already holds every
  section; nothing is added to it.
- `Lagrange.Engine.Pipeline.Dsl` stays for one pin as `use Lagrange.Engine.Flow`
  plus a compile warning naming the replacement, then is deleted.
- Lagrange's own 18 callers move in this change; the starter template is among them, so a new product
  starts on `Flow`. axonn moves its 11 files in `use-the-one-flow-dsl`;
  Reelsberry has none.
- `engine/FR-399` names the flow declaration instead of `Pipeline.Dsl`.
- **BREAKING** (second pin): `Lagrange.Engine.Pipeline.Dsl` is removed; the
  engine CHANGELOG names it under `### Breaking`.

## Non-Goals

- Merging `Pipeline.Info` into `Flow.Info`; both read the same extensions.
- Renaming the `pipeline` section or any DSL entity.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `engine`: `engine/FR-399` names the flow declaration.

## Impact

`packages/lagrange_engine/lib/lagrange/engine/pipeline/dsl.ex`, `flow.ex`,
18 Lagrange callers, `usage-rules.md`, `README.md`, the generated DSL docs
under `documentation/dsls/`, the api snapshot and CHANGELOG.

## Consumers

- axonn: 11 files (12 `use` lines) `use Lagrange.Engine.Pipeline.Dsl` today.
- Reelsberry: no module does; its vendored skill reference regenerates from Lagrange's usage rules.

Cost: none added; one module removed.
Escape hatch: none needed; the sections are unchanged.
