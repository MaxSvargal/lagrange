## Context

See proposal.md, "Why", for the cause. This section reads it against the
code on `server/main` at `e7c093471`.

## Evidence

MEASURED 2026-11-18 on the dev1 loop host, from the RESHER loop
database's events: the code loops of changes 91 and 193 recorded only
`skipped` task events, each with the reason "attended: a person does this
task, not the unattended loop", and ended `waiting`. What the code says:

1. **Two counts.** `Tasks.runnable?/1` (`loop/tasks.ex:58-60`) checks the box,
   the id and the `operator` marker. `Tasks.pick/2` (`loop/tasks.ex:43-55`)
   filters by `runnable?/1` and then removes each task for which
   `attended/1` (`loop/tasks.ex:111-114`) or a Ready finding of kind
   `:mix_task` or `:waits` gives a reason.
2. **The watch reads the first.** `read/2` of the watch's rows builds `tasks:
   Enum.count(all, &Tasks.runnable?/1)` (`loop/watch.ex:942`). The start pass
   of `decide/2` (`loop/watch.ex:373-420`) has no test of the count; the count
   appears only in the line packing (`loop/watch.ex:829`, `:804`) and in a
   dependent's blocker text for `tasks == 0` (`loop/watch.ex:780`).
3. **A waiting end leaves no trace in the watch.** `ended/3`
   (`loop/watch.ex:1245-1266`) keeps a change's newest loop only when its
   outcome is `failed` or `stalled`; `ran_reason(_id, nil)`
   (`loop/watch.ex:740`) then gives no waiting line, and a new base commit
   makes the change a candidate again.

## Existing requirements this change extends

- `coding-loop/FR-235` (the loop skips the tasks it cannot do): the
  picker's rule; FR-554 makes the watch read it.
- `coding-loop/FR-421` (`keep-the-inbox-to-decisions`, approved, 0 of 8):
  the inbox holds decisions and person actions, `status` holds the
  waits. FR-555's item is a person action; the `Waiting:` line is the
  wait.
- `coding-loop/FR-441` and `coding-loop/FR-443`
  (`hold-work-only-for-its-own-cause-and-say-so`, approved, 0 of 9): see
  proposal.md. FR-554 is written against the picker's skips, so the
  `needs` skip of FR-443 falls under it when that lands; no
  `depends_on`.
- `verification/FR-1118`, `verification/FR-1119`
  (`queue-every-persons-decision-in-one-place`, approved, 10 of 12): the
  person queue already lists each attended task with its steps. FR-555's
  item points at it and does not copy the steps.

## Goals / Non-Goals

**Goals:** no loop starts for a change it would only skip; the person
learns once, per change, that the change waits on them.

**Non-Goals:** new attended markers; running person steps; archiving.

## Decisions

### D1 - one reading of the picker

`Tasks.skips/2` returns `{runnable, skipped}` as `pick/2` does, and
`pick/2` becomes a call of it, so the watch and the loop cannot drift.
The row keeps `tasks` (now `length(runnable)`) and adds `skipped`, a map
of reason kind to count: `attended`, `unready`, and later `needs`. The
kind is a tag the picker returns with each reason instead of a parse of
the reason text.

The start pass of `decide/2` gains one branch before the room test: a
row with `tasks == 0` and a non-empty `skipped` waits with
`every open task is skipped: <counts>`. A row with `tasks == 0` and no
open task at all is FR-441's and keeps today's path.

Alternative: make `runnable?/1` exclude attended tasks. Rejected: other
callers (`status`, the stall and finish reads) mean "open task" by it,
and an attended-only change must still count as unfinished so that its
dependents wait and FR-441 does not archive it.

### D2 - the item, beside `critical/2`

A pass `attended_only/2` runs where `critical/2` runs: for each approved
row whose `skipped` holds only `attended` and whose `tasks` is 0, it calls
`Inbox.open/2` with `kind: "attended"`, `addressee: "person"`, the change,
`key: "attended-only:<change>"` and the reason, then `Inbox.revise/3`
with the same key so a changed task list rewrites the open item. It ends
with `Inbox.close(root, "attended-only:", keys)`, which closes every
item of the prefix not opened this tick. `Inbox.open/2` returns the open
item for an existing key, so three ticks keep one row (S1).

The reason reads `every open task needs a person: 3.1, 3.2 (person/91-stand.md); see mix gatehouse.needs_person`.
`person_items/1` already feeds the row's waiting line through
`finished_wait/2`'s "waiting on the person's item" text; D1's line
appends `; waiting on the person's item` when the key is open.

Alternative: one item for all attended-only changes. Rejected: the person
acts per change, and closing per change keeps the close rule local.

### Reuse record

- `Lagrange.Loop.Tasks.pick/2`, `attended/1`, `runnable?/1`: `pick/2`
  is rebuilt on the new `skips/2`; `runnable?/1` is unchanged.
- `Lagrange.Loop.Inbox.open/2`, `revise/3`, `close/3`: reused as
  `critical/2` and the orphan pass use them.
- `Lagrange.Loop.Watch.critical/2`: the model of the per-change item
  pass.
- `Lagrange.Loop.Watch.person_items/1`: the waiting line's link to the
  item.
- `mix gatehouse.needs_person` and `Gatehouse.OpenSpec` person items:
  named in the reason, not reused in the loop; the loop does not read
  the gatehouse person manifest.

### Enforcement

The scenarios in `contract.yaml`, run by the `lagrange_loop` suite in
`prepush`, with the watch's tick driven on a fixture repository as
`watch_finished_test.exs` does.

## Risks / Trade-offs

- [A Ready finding flips between ticks] -> the change waits one tick
  more or starts one tick later; it is never started for nothing.
- [A person ticks the attended task on a lane, not the base] -> the item
  stays until the base holds the tick, as the person queue's branch
  listing (`verification/FR-1119`) shows.
- [Old loops of 91 and 193 left `waiting` outcomes] -> no data change;
  the next tick reads the tasks and opens the item.

## Migration Plan

No data migration. Rollback is a revert; items of the `attended-only:`
prefix are then left open until a one-off `Inbox.close(root,
"attended-only:", [])` closes them.
