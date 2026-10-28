## Context

Both entry points list `Pipeline.Dsl.Extension`, `Flow.Dsl.Extension` and
`Executors.Model.Dsl`; `Flow` adds `Flow.Observability`. Its verifier
refuses an `slo` on an undeclared step and a ratio outside (0, 1); with no
`observability` section it has nothing to check.

## Decisions

- **Survivor `Lagrange.Engine.Flow`.** It is the superset, the
  `Pipeline.Dsl` moduledoc already calls a pipeline "a flow whose stages
  read as model or tool steps" (`agents/FR-461`), and Lagrange's callers
  mostly use it. The specs name `Pipeline.Dsl` once (FR-399) and call the
  declaration "a pipeline" in prose; the prose stays, since `pipeline` is
  still a section of the flow.
- **One-pin shim, then delete.** axonn pins Lagrange by git (Reelsberry has no caller);
  deleting at once breaks their next bump. The shim warns at compile time
  so the products' `--warnings-as-errors` builds show the move as a task,
  not a break; the products move in the same pin bump.

## Reuse record

- `Lagrange.Engine.Flow`: reused as is.
- `Spark.Dsl` `default_extensions`: unchanged.
- `gatehouse.api` `### Breaking`: reused for the removal.

## Enforcement

After the second pin, `git grep "use Lagrange.Engine.Pipeline.Dsl" -- packages apps`
is empty except the CHANGELOG (`Pipeline.Dsl.Extension` keeps the bare name); `gatehouse.api` refuses the removal without the
`### Breaking` line.

## Risks / Trade-offs

- [Adding `Flow.Observability` to a former `Pipeline.Dsl` module changes
  its compile] → its transformer and verifier act only on a declared
  `observability` section; task 1.1 compiles all 18 callers and diffs
  `Pipeline.Info` output before and after.
- [Products build with warnings as errors] → they move in the same bump
  that brings the warning.

## Migration Plan

Pin N: shim with warning; Lagrange callers moved. Products move. Pin N+1:
shim deleted.
