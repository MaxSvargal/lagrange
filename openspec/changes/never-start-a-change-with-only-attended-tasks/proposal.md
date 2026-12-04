## Why

The watch starts a loop for a change whose every open task is one the
loop skips. MEASURED 2026-11-18 on the dev1 loop host: RESHER changes 91
and 193 each got a code loop whose only task events were `skipped` with
the reason "attended: a person does this task, not the unattended loop",
and each loop ended `waiting`. No task moved; the loops held slots of the
turn limit and told nobody that a person was needed.

The cause is two counts of "open task" that disagree:

- `Lagrange.Loop.Tasks.runnable?/1` (`loop/tasks.ex:58-60`) is true for any
  open task with an id and no `operator` marker. It does not look at
  `{person: ...}` or `(attended`.
- `Tasks.pick/2` (`loop/tasks.ex:43-55`) is what a loop runs: it drops the
  attended tasks and the unready ones (a Verify that names a Mix task the
  checkout lacks, a `waits` finding) as `skipped`.
- The watch's row counts `tasks: Enum.count(all, &Tasks.runnable?/1)`
  (`loop/watch.ex:942`), so a change with two attended tasks reads `tasks: 2`
  and passes as startable.
- The loop then ends `waiting`. `ended/3` (`loop/watch.ex:1245-1266`) records
  only `failed` and `stalled` outcomes, so `ran_reason/2` gives such a
  change no line (`loop/watch.ex:740`), and the next base commit starts it
  again.

## What Changes

- **The watch counts what a loop would run (`coding-loop/FR-554`).** The
  row's task count is the number of tasks `Tasks.pick/2` returns to run,
  not the number `runnable?/1` accepts. A change with open tasks of which
  the picker skips every one is not started; `status` lists it under
  `Waiting:` with the count of skipped tasks by reason.
- **A change with only attended open tasks raises one person item
  (`coding-loop/FR-555`).** The watch keeps one inbox item addressed to the
  person per such change, keyed by the change, naming its attended tasks
  and pointing at `mix gatehouse.needs_person`, the person queue of
  `queue-every-persons-decision-in-one-place` (`verification/FR-1118`,
  `verification/FR-1119`). It is opened once and revised in place, never
  once per tick, and it closes when the change has a task the loop runs or
  no open attended task.

### Relation to `hold-work-only-for-its-own-cause-and-say-so`

That change (approved, 0 of 9 tasks) adds `coding-loop/FR-441`, the
archive of a landed change with no open task, and `coding-loop/FR-443`,
the `{needs: R}` skip with one person item per resource. An attended-only
change has open tasks, so FR-441 does not archive it, and FR-554 keeps it
from being started. A task FR-443 skips for `needs` is one more reason
`Tasks.pick/2` skips, so FR-554 leaves a change of only such tasks
unstarted too; its item stays FR-443's per resource, and FR-555 adds no
second item for it. The attended item is per change because the person's
action is the change's own steps, not a machine shared across changes.

## Non-Goals

- Changing which tasks are attended (`coding-loop/FR-235`) or how the
  picker decides it.
- Running the attended steps, or the person queue's own listing
  (`verification/FR-1119`), which already lists each attended task.
- Archiving or closing a change whose only open tasks are attended.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: the watch starts a change only when the picker would run
  one of its tasks, and keeps one person item per change whose open tasks
  are all attended.

## Impact

- `packages/lagrange_loop`: `Lagrange.Loop.Watch` (the row's `tasks`
  count, the waiting line, a new pass beside `critical/2` for the item),
  `Lagrange.Loop.Tasks` (a `skips/2` read of `pick/2`'s reasons for the
  row).
- No resource, attribute or migration: the item is an `Inbox` row with a
  new key prefix.
- Products: RESHER stops spending loop slots on changes 91 and 193 with
  the next pin bump.
