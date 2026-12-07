## Why

On 2026-11-15 the Lagrange loop had 125 converged runs and 67 runs
waiting because the task was "blocked on an undone task of the same
change". The RESHER loop had 21 more (design.md, Evidence). The loop
dispatched each of them before the task it builds on had converged:

- When a task parks, `coding-loop/FR-005` has the runner "go on with the
  next open task", and the order of `coding-loop/FR-348` counts a parked
  task as no longer open. So the next task runs on a tree that lacks its
  predecessor's work. Its agent finds that out, writes `blocked: task X`
  and parks too.
- Each such park counts against the stream breaker
  (`coding-loop/FR-031`). The Lagrange stream `gates` was held at an own
  park share of 0.4 against a ceiling of 0.3, and the RESHER streams
  `core` and `V` at 1.0.
- Three parks with the same text open one alert and place the hold
  `change:<id>` (`coding-loop/FR-286`): 17 Lagrange runs were held that
  way. When the first task later converges, nothing re-queues the tasks
  that waited on it, and no hold the loop placed lifts when its cause is
  gone.

The waste is a turn spent to learn that a task's predecessor is undone,
a park that reads as a failing stream, and a hold that outlives its
cause.

## Evidence

Read by lane loopanalysis-1202 on 2026-12-02 from `lagrange_loop_dev1`
(`items` of kind `ask`, classed by their reason text), last 7 days. Not a
timed measurement:

- Asks that wait on a prerequisite or on an order ("blocked: task",
  "waits on", "depends on", "has not landed"): Lagrange 72 asks on 67
  runs held 4391 run-hours, median 3957 minutes, 12 still open; RESHER
  31 asks on 29 runs held 1810 run-hours. Together they are the largest
  class of run-hours parked in the week, ahead of harness faults (5817).
- In RESHER about 60 changes wait on change 08, whose run 1300f65e waits
  on an ask; change 154's run e6947dce waits the same way.
- Every such run held a loop and, while it waited, a slot: the watch
  then refused 118 startable Lagrange changes for want of a slot.

## What Changes

- **A task runs only after the tasks it builds on converged
  (`coding-loop/FR-465`).** A task's predecessor is the task before it in
  `tasks.md` unless the task declares otherwise: `{after: ID, ...}`
  replaces the default predecessor and `{after: none}` removes it. The
  edges `coding-loop/FR-348` infers stay on top. A task whose predecessor
  is open, parked or waiting is `queued`: no run, no park, no ask. A task
  the picker skips for a person or a resource is passed over in the
  default chain.
- **A park on an open task of the same change is a dependency wait
  (`coding-loop/FR-466`).** When the note's `blocked` text names an open
  task of the change by number, or its `blocked_on` names one, the park
  records the cause `dependency` without a model's judgement, opens no
  ask, and takes no place in the breaker window or the count of
  `coding-loop/FR-286`. The task is queued after the task it named.
- **A converged task re-queues the tasks that waited on it
  (`coding-loop/FR-467`).** The waiting runs are withdrawn as
  `coding-loop/FR-248` withdraws a run the picker now skips, and their
  tasks run again in the same loop, or the watch starts the change at its
  next tick. The first tick after the deploy applies the same rule to the
  existing backlog.
- **A hold the loop placed lifts when its cause is fixed
  (`coding-loop/FR-468`).** The watch lifts the `change:<id>` hold of
  `coding-loop/FR-286` when fewer than three runs still wait on its ask,
  and a park-share breaker hold when the window, re-read with the parks
  that since converged or were withdrawn counted as no park, is at or
  under `park_ceiling`.
- MODIFIED `coding-loop/FR-005`: the loop goes on with the next open task
  whose predecessors converged.
- MODIFIED `coding-loop/FR-348`: readiness means converged, and a
  reordering under `batch_rule: :affinity` needs an `{after:}` marker.

## Non-Goals

- Dependencies between changes. `depends_on` and the inferred order
  between changes stay as `infer-dependencies-from-contracts` gives them.
- The park causes person and machine, the breaker expiry, hold lift
  conditions and the hold rows. They are `hold-work-only-for-its-own-cause-and-say-so`
  (`coding-loop/FR-442`, `coding-loop/FR-031`, `coding-loop/FR-444`,
  `coding-loop/FR-445`); this change adds to them and depends on it.
- Answering a waiting run inside the watch
  (`hand-an-answer-back-to-the-watch`). A dependency run is withdrawn and
  started again, so it needs no answer.
- Narrowing `coding-loop/FR-363`, which holds a change while one of its
  picked tasks has a waiting run on a real ask. After this change a
  dependency wait is withdrawn, so it no longer holds the change.
- The stalls of "one finding failed three times". No change here reads a
  finding.

## Risks and decided questions

- A change written for the old order with independent tasks in sequence
  now runs them one after another. That is slower only while an earlier
  task parks, which is the case this change removes; an author marks a
  truly independent task `{after: none}`. Decided in design.md, D1.
- Withdrawing rather than answering a dependency run is decided in D4.
  One question stays open for the person: whether to switch to an answer
  delivered by the watch once `hand-an-answer-back-to-the-watch` lands
  (design.md, Open questions).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: MODIFIED `coding-loop/FR-005` and `coding-loop/FR-348`;
  ADDED `coding-loop/FR-465` to `coding-loop/FR-468`.

## Impact

- `packages/lagrange_loop`, the app `lagrange_loop`:
  `Lagrange.Loop.Schedule` (predecessors and readiness),
  `Lagrange.Loop.Tasks` (the `queued after` skip reason),
  `Lagrange.Loop.Runner` (the `queued` event, the dependency cause, the
  re-queue at a converged task), `Lagrange.Loop.Watch` (the withdrawal of
  the backlog, the start of a change with a ready queued task and the
  hold lifts), `Lagrange.Loop.StreamCost` (the re-read window),
  `Lagrange.Loop.Inbox` (no ask for a dependency park, the alert of
  `coding-loop/FR-286` closed at its lift) and `Lagrange.Loop.PlanCheck`
  (an `{after:}` that names no task).
- The lane protocol's task marker paragraph: `{after: none}`.
- No resource, attribute or migration.

## Metric

- Runs parked on an undone task of the same change: 67 in the Lagrange
  loop and 21 in the RESHER loop on 2026-11-15. Target 0.
- Hours a loop-placed hold stayed after its cause was gone: unmeasured
  today, as nothing records the cause's end. Target 0 after the first
  watch tick.
