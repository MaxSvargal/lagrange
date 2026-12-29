## Context

`Lagrange.Engine.StageExecution` decides whether a stage that ended continues or settles. A successful harness status with a moved workspace read as running out of room for any role, so a role that cannot write the workspace kept continuing on edits it did not make.

## Evidence

- `packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:156-162`: `out_of_room?/2` reads workspace movement as running out of room only when `writes?/1` finds the stage role's `:workspace` capability is `:writes`.
- `packages/lagrange_engine/test/lagrange/engine/stage_continuation_count_test.exs:133-186`: `agents/FR-1951/S1` to `S3`, the read-only role, the writer and the explicit turn limit.

## Decisions

### D1. Gate the workspace signal on the role's write capability

`out_of_room?/2` takes the workspace signal only for a role whose `:workspace` capability is `:writes` (`Pipelines.capability/3`); an explicit `error_max_turns` keeps its meaning for every role.

## Risks / Trade-offs

A writer that only reads in a given turn still continues on its own earlier edits, as before.

## Migration Plan

None; behaviour only.

## Open Questions

None.

## Forward review

### Related changes

None open that change the continuation decision.

### Options

Two-way door: reading the result text for progress was rejected; the role's declared capability is already on the pipeline.

### Load and time budget

One capability lookup per ended stage, before the existing git status read.

### Complexity

O(1) per ended stage.

### Resource bounds

Continuations stay within the configured budget; the change only removes continuations.

### Recursion and re-entry

None.

### Failure and degraded mode

A failed workspace measurement already reads as no movement, so a role never gains a continuation from an error.

### Security and tenancy

No new data is read; the role and run are the stage's own.

### Public interface

None; `out_of_room?/2` and `writes?/1` are private.

### Observability

The stage settles with its actual result, as recorded today.

### Second and third step

Other signals that imply progress can be checked against the same capability when they appear.

### Grounding

`packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:156`,
`packages/lagrange_engine/test/lagrange/engine/stage_continuation_count_test.exs:133`.
