## Why

`Lagrange.Engine.Check` declares four optional callbacks (`packages/lagrange_engine/lib/lagrange/engine/check.ex:32`) and `Lagrange.Engine.Tool` five (`packages/lagrange_engine/lib/lagrange/engine/tool.ex:31`). The engine probes them three ways:

- `Lagrange.Engine.Checks` keeps a private copy of `Pipelines.call/4`, `optional/4` (`packages/lagrange_engine/lib/lagrange/engine/checks.ex:364`), and calls it by atom for `recorded` (`:146`), `failures` (`:155`) and `carried` (`:358`).
- `Lagrange.Engine.Escalation` probes `escalation/2` inline (`packages/lagrange_engine/lib/lagrange/engine/escalation.ex:117`).
- The tool executor probes `estimate/2` inline (`packages/lagrange_engine/lib/lagrange/engine/executors/tool.ex:55`).

`Tool` already holds two of its defaults beside their callbacks, `deterministic?/1` and `run_scoped/1` (`packages/lagrange_engine/lib/lagrange/engine/tool.ex:50-61`), and the executor calls those. The other probes repeat the rule at each site, and a misspelt atom in `optional/4` compiles and answers the default: a check whose `carried/1` is never read.

## What Changes

- `Check` gains `carried/2`, `recorded/2`, `failures/2` and `escalation/3`, and `Tool` gains `estimate/3`, each `@doc false`, taking the implementing module first and answering the callback's result or the default its site passes today, through `Pipelines.call/4`.
- `Checks`, `Escalation` and the tool executor call them; `Checks.optional/4` goes. `carried/2` builds its default with the private `jsonable/1` (`packages/lagrange_engine/lib/lagrange/engine/checks.ex:370-376`), which moves to `Check` as a `@doc false` function that `Checks` calls where it does today.
- A check or a tool keeps `@behaviour` and the callbacks it defines.

## Non-Goals

- Probes that are not optional callbacks: the DSL verifiers, which check a product's module, and the Spark or macro introspection (`spark_dsl_config/0`, `__calls__/0`, `__identity__/0`, `__sends__/1`).
- MCP tool probes in `packages/lagrange_engine/lib/lagrange/engine/mcp.ex:125-132`, which fall back to `definition/0` and ask `available?/1`, neither a callback of an engine behaviour.
- `Flow.Step` callbacks probed in `flow/runner.ex`, which `keep-the-flow-runner-to-its-step-walk` rewrites.

## Impact

- `packages/lagrange_engine`: `check.ex`, `tool.ex`, `checks.ex`, `escalation.ex`, `executors/tool.ex`; a new test.

## Consumers

- RESHER: its `config/config.exs` binds no engine port and it declares no check or tool, as it does not list `lagrange_engine` today; nothing changes.
  Cost: none.
  Escape hatch: none needed.
- Axonn: its pipelines declare checks and tools; each optional callback is called with the same arguments and the same default.
  Cost: none, no change to a check or tool module.
  Escape hatch: none needed.
