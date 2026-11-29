## Context

The picker asks `Gatehouse.OpenSpec.Ready` which tasks are ready and
`Lagrange.Loop.Schedule` for the order inside a change. Both read the
change as checked out in the loop's worktree, so an approval made on a
train, or a dependency archived on a branch that has not landed, reads
as met. A task of another change has no marker at all.

## Goals / Non-Goals

**Goals:** no turn is spent on a task whose prerequisite is not on the
base; the wait says what it waits for.

**Non-Goals:** reading free text as a dependency; ordering inside one
change.

## Decisions

- **D1. The base head is the only truth.** Prerequisites are read with
  `git show BASE:path`, never from the worktree. *Alternative:* the
  worktree tree. Rejected: a train branch approves before it lands.
- **D2. `{after: NAME#ID}` for a task of another change.** It reuses the
  `{after:}` marker; `#` separates the change from the task id.
- **D3. Leading numbers resolve once per tick.** A product whose change
  directories start with a number (`151-...`) maps the number to the
  directory; an ambiguous number is a lint finding, not a wait.
- **D4. A withdrawal is not an outcome.** The run ends `withdrawn` with
  cause `dependency`; it is out of the breaker window and the stall
  count, as `coding-loop/FR-467` does.

## Risks / Trade-offs

- [A prerequisite that never lands queues a task forever] -> the wait
  line and `status` name it; `notice-a-loop-host-idle-behind-asks`
  raises an idle host.
- [A cross-change marker names a task id that was renumbered] -> the
  marker reads as unmet and the wait line names the missing id.

## Migration Plan

At the first tick after the change lands the picker re-reads the
backlog: waiting runs whose prerequisite is unmet are withdrawn and
queued. Rollback: revert; tasks start as before.

## Open Questions

- Should an approval on a train count once the train's prepush is green?
  Recommended: no; only the base counts.

## Reuse record

- `Gatehouse.OpenSpec.Ready.tasks/3` and the "lands" phrase reader.
- The withdrawal of `coding-loop/FR-248` and `FR-467`.

## Forward review

### Related changes

- `run-a-task-after-the-tasks-it-builds-on`: required, same-change order.
- `keep-a-product-loop-moving-in-task-order`: reads task numbers in asks.
- `refuse-task-dependencies-the-picker-cannot-read`: the marker.

### Options

Two-way door: the read moves from worktree to base; no new setting.

### Load and time budget

One `git show` per prerequisite per tick, cached by base sha.

### Complexity

O(open tasks x prerequisites) per tick, cached per base sha.

### Resource bounds

None new; fewer runs start.

### Recursion and re-entry

A queued task is re-read at each tick and when the base moves.

### Failure and degraded mode

If the base cannot be read the task is `queued` with reason `base
unreadable`, never started.

### Security and tenancy

n/a: loop bookkeeping only.

### Public interface

Marker `{after: NAME#ID}`, the wait-line words. Compatible.

### Observability

`status` wait line; `metrics` counts runs withdrawn for a prerequisite.

### Second and third step

A product pin raise brings these rules to RESHER.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/tasks.ex`,
`packages/lagrange_loop/lib/lagrange/loop/schedule.ex`,
`packages/gatehouse_openspec/lib/gatehouse/open_spec/ready.ex`.
