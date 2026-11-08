## Why

An unattended loop on the server parked a task whose blocker was another
change not yet landed. The coder's closing note had no `rest_tokens`, so the
runner called it an overflow, parked it with "split the rest ... estimate nil",
and committed a ticked subtask "6.1.1 Stable part: `tasks.md`" that stood for
no work. The line also landed under section 7, because `add_subtask` used the
task's line from before earlier tasks grew `tasks.md`. Separately, `mix
lagrange.loop log` crashed: the store keeps `radius` and `outcome` as text,
and an unconstrained atom attribute cannot load a string whose atom the VM has
not created yet.

## What Changes

- **A blocked note parks with its blocker (`coding-loop/FR-234`).** The closing
  note takes an optional `blocked` string; the coder is told to set it when the
  task cannot be done in this checkout. The runner parks the task with
  "blocked: task ID: TEXT", records the overflow event with outcome `blocked`
  and adds no subtask.
- A stable part never consists only of the change's own `tasks.md`, and its
  subtask goes under the task's current line.
- The store's atom attributes (`radius`, `outcome`, the engine's `stop_code`
  and a host row's `unit`) name their closed sets, so `log` reads them.

## Non-Goals

- Parking a task that reports `blocked` without hitting the soft limit.
- A new outcome or exit code for the loop.

## Risks and decided questions

- Risk: a coder sets `blocked` for a task it could finish. The park keeps its
  diff under the run's ref and the ask names the text for a person to judge.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-234`.

## Impact

- `packages/lagrange_loop`: `Prompt` (schema, system text), `Runner`
  (`overflowed`, `stable`, `add_subtask`), `Store.Loop`, `Store.TaskRun`.
- `packages/lagrange_engine`: constraints on `Experiment.stop_code` and
  `HostConsumption.unit`. The columns stay text; no migration.
