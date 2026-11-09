## Context

`Runner` builds its task list from `Tasks.open/2`, which drops only
`{operator: ...}` tasks. A task a person must do, or one that cannot start
before another change lands, reached the coder and ran until it gave up.

## Decisions

### D1. The picker decides, in `Tasks.pick/2`

`pick/2` splits `open/2` into runnable tasks and `{task, reason}` pairs. The
attended test is the `person` marker or the text `(attended`. The landing
test reads `after|once|when|until` + a backticked change id + `lands` or
`has landed`, and holds while `openspec/changes/<id>` exists in the loop's
checkout; archiving moves it away. `open/2` stays as it is for the planner
and the watcher.

### D2. A skipped change waits

`Runner` records one `skipped` event per task, puts each change with a
skipped task in the held set, and counts it `waiting`, so the finish gate and
landing never run over unticked tasks and dependents wait. Its other tasks
still run.

### D3. Status reads the events

`Status.metrics/1` lists the last `skipped` event per change and task; the
report prints them under "Skipped:".

## Reuse record

- `Tasks.open/2` and the task parser's markers are reused.
- The held-set path of `coding-loop/FR-038` carries the wait to dependents.
- Candidates for a shared helper: none; one consumer.

## Enforcement

`coding-loop/FR-235` in `packages/lagrange_loop/test/lagrange/loop/skip_test.exs`.
