## Why

A stage that runs out of room is continued at once and again, up to the
bound, even when the application it builds is down: the coder re-asks
against an app that cannot answer, and each continuation is spent with
no chance of progress
(`packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:117`,
`packages/lagrange_engine/lib/lagrange/engine/stage_execution.ex:180`).
Axonn's `recover-stopped-builds` task 2.5 needs this and cannot make it
in Axonn: the engine is a pinned dependency there.

## What Changes

- The engine reads an optional probe, configured as a module under the
  pipeline's settings, before it continues a stage. While the probe says
  the run's application is down, the verdict is `:settle`, so the stage
  ends on its own result instead of spending a continuation.
- Continuations are spaced by a delay that doubles from the first and
  stops at a cap, both in the pipeline's settings.
- With no probe configured the verdict is as today.

## Impact

`packages/lagrange_engine`: `Lagrange.Engine.Pipeline` settings,
`Lagrange.Engine.StageExecution`, and its tests. Axonn configures the
probe with its materialized app's state once the pin holds this.

## Consumers

- Axonn: `apps/axonn/lib/axonn/build/checks/materialized_application.ex`
  (`recover-stopped-builds` task 2.5) configures the probe with its
  materialized app's state and sets the delays, after a pin that holds
  this change.
- Lagrange hosting: the platform build of simple projects
  (Axonn `run-simple-projects-on-the-platform`, the 3.x splits) runs
  coder stages against a sandboxed app and answers the probe from
  `packages/lagrange_hosting/lib/lagrange/hosting/beam/workspace_probe.ex`.

Cost: three optional settings and one behaviour in `lagrange_engine`.
Escape hatch: a product leaves `continuation_probe` unset and the delays at 0, and the engine behaves as before.
