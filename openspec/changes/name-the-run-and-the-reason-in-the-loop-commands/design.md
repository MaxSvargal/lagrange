## Context

`inbox` prints `Inbox.entries/2` as tab-separated fields with no id (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1139`); `answer` resolves a run by id prefix (`Decide.run_for/2`). The watch builds `waiting on ...` texts per change (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1127`) and logs them. `pause --reason` records a reason on the hold (`coding-loop/FR-436`); the `resume` forms (`lagrange.loop.ex:370` to `:400`) take none.

## Decisions

### D1. The first field is the id to act on

`Inbox.entries/2` already carries `task_run_id` for an ask (`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:602`). The line becomes `ID addressee kind change task reason evidence`, ID the first 8 characters of the run id, or of the item id for an item with no run. The withdrawn line names `loop LOOP_ID` explicitly.

### D2. One line per change, split, never cut

Task 1.1 first finds where the cut happens (the journal's line limit or the logger's `max_size`) and records it in the task. Whatever the limit, the watch writes one line per waiting change and splits a longer one at a blocker boundary into `CHANGE (cont.)` lines under the limit; no blocker is dropped.

### D3. The lift carries the reason

Each `resume` form passes `--reason` to the hold's lift; the lift event's payload gains `reason`. A resume without it records none, as today.

## Risks / Trade-offs

- A script that reads the inbox's first field as the addressee breaks. `mix lagrange.loop inbox` is read by people and the steward's ask stream, not by its text; the steward reads the database.

## Migration Plan

None.

## Open Questions

None.

## Forward review

### Related changes

- `keep-the-inbox-to-decisions`: what the inbox holds; this draft changes only the line's first field.
- `hold-work-only-for-its-own-cause-and-say-so`: pause reasons; D3 is the resume side.

### Options

Two-way door: Printing both ids on every line: rejected, one id to act on is the point.

### Load and time budget

None measurable.

### Complexity

O(blockers) per waiting change for the split.

### Resource bounds

Each journal line under the measured limit.

### Recursion and re-entry

None.

### Failure and degraded mode

n/a.

### Security and tenancy

n/a.

### Public interface

The inbox line's first field; `resume --reason`.

### Observability

The whole blocker lines in the watch journal; the lift's reason in `status`.

### Second and third step

The steward's digest can print the same first field, so a digest line is answerable as is.

### Grounding

`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:1106`,
`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:2473`,
`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1127`,
`packages/lagrange_loop/lib/lagrange/loop/inbox.ex:602`.
