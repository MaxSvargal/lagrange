# axonn_engine_contract usage rules

The contract a product writes against to run on the Axonn engine. It holds
the declarations and behaviours; the engine that runs them is the
platform's (`apps/axonn`), not this package.

## Pick the DSL

- `use Axonn.Engine.Pipeline.Dsl` for a pipeline of roles: model or tool
  stages, gates a person answers, checks between stages.
- `use Axonn.Engine.Flow` for a durable process of steps: `step`, `map`,
  `wait`, `branch` and child `flow`s, each step a module implementing
  `Axonn.Engine.Flow.Step`. A flow takes every pipeline section too.
- Register the module in `config :axonn, :pipelines`; the engine runs only
  registered declarations.

## Declare, never infer

- The declaration is checked when it compiles. A stage's `next`, a role's
  module, an artifact's producer, a check's name, a gate's effect, a hook's
  `{module, function}` and arity: each must resolve, or the build fails
  naming it. Fix the declaration; never silence the verifier.
- Every artifact type has one author: one stage's role or one gate.
  Other stages `consumes` it or `proposes` a revision.
- A model option (`subjects`, `grants`, `sections`, ...) is declared in the
  `model` section's `role_options` under its concern (`tools:`,
  `escalation:`, `prompt:`, `watch:`), never flat and never on the role.
- Hook modules must not read the pipeline at compile time: the verifiers
  load them.
- Never delete a role, stage or artifact type that runs have recorded:
  retire it (`retired_role`, `retired_stage reads_as:`,
  `retired_artifact`) so old runs still read.

## Read a declaration

`Axonn.Engine.Pipeline.Info` (`stages/1`, `artifacts/1`, `tools/1`,
`gates/1`, `capacity/1`, ...), `Axonn.Engine.Flow.Info` and
`Axonn.Engine.Executors.Model.Info.role_options/2`. Never read Spark's
DSL state directly.

## Sub-rules

- `axonn_engine_contract:pipelines`: sections, stages, artifacts, gates.
- `axonn_engine_contract:flows`: steps, waits, maps, compensation.
- `axonn_engine_contract:checks_and_tools`: `Check`, `Tool`, `Roles.Role`.
- `axonn_engine_contract:seams`: the product seam behaviours.
