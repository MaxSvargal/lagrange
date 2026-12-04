## Why

On 2026-11-19 the RESHER watch listed three changes whose loops had ended
`failed` one to two days before. Each wait line read "its loop L ended
failed at T; the watch does not start it again"
(`packages/lagrange_loop/lib/lagrange/loop/watch.ex:683`), and nothing else
happened: no retry, no item, no one told. Observed by the orchestrator, not
a timed measurement.

Each path to a `failed` loop has its own rule, and the rules leave gaps:

- An orphaned unit is retried `unit_retries` times, then parked with an
  item (`coding-loop/FR-273`, landed).
- A platform crash (`:killed`, an OOM kill, a signal, an undefined function
  in a platform module) starts again after a backoff, three times
  (`coding-loop/FR-325`, approved, open).
- A loop ended by a harness fault alone is restarted once the fault's hold
  lifts (`coding-loop/FR-385`, approved, open).
- A stalled change retries when its base moves (`coding-loop/FR-476`).

A crash classed `change`, a harness fault with no hold to lift (a turn
timeout, a network error), and a loop whose retries ran out all end
`failed` with no item and no retry. `Runner` returns `:failed` after a
harness fault (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1853-1856`); the watch then counts the change as
run for good (`packages/lagrange_loop/lib/lagrange/loop/watch.ex:1249`). A failed loop is the one outcome that can
be silent forever.

## Evidence

Read by the orchestrator on 2026-12-02 from the RESHER loop on 130, last
24 hours: 23 task runs, 1 converged, 17 waiting, 91 failed loops. The
loops of RESHER changes 217 and 154 failed about 90 times in that day
before the watch stopped them: each path that restarts a failed loop
kept its own count, so no single bound held the change (a retry storm).
Not a timed measurement.

## What Changes

- **Every failed loop is triaged (`coding-loop/FR-570`).** At the tick
  after a loop ends `failed`, the watch gives it one class from the
  evidence it already records: `transient` (an OOM kill or signal, a turn
  or unit timeout, a harness fault, a gate that ended on the environment or
  on load, a refused preflight with exit 75, a fault the platform attributes
  to the host as `coding-loop/FR-499` reads it) or `merits` (any other
  crash, a refusal, a spent bound). A `transient` loop starts again from its
  branch after a backoff of 10 minutes doubling to 60, at most
  `failed_retries` (default 2) times per change and class. A `merits` loop,
  or a `transient` one past its retries, is parked with one orchestrator
  item naming the change, the class, the first line of the last error, the
  dependants it holds and the recommended answer. The paths of
  `coding-loop/FR-273`, `FR-325`, `FR-385` and `FR-476` keep their own
  counts; this rule takes every failed loop none of them took. Above all
  of them, a change whose newest loop failed starts at most
  `failed_retries` plus one times in any 24 hours, by any path; past that
  ceiling it is parked with the same item until it is answered.
- **The wait line says which (`coding-loop/FR-571`).** A failed change's
  line, in its own entry and its dependants', reads "failed (CLASS);
  retries at TIME (retry N of M)" or "failed (CLASS); parked, item ID".
  `metrics` counts per day the failed loops by class, the retries that
  converged, and the failed loops left with neither a retry nor an item,
  which is 0 by construction and an alarm when not.

## Non-Goals

- Changing the four existing retry paths, their settings or their counts;
  the daily ceiling bounds them from above and leaves each as it is.
- Retrying a loop a person stopped (`stopped`) or withdrew
  (`coding-loop/FR-503`).
- Delivering the item to a person; the item is the inbox's, and
  `raise-an-unseen-item-past-its-age` carries any item that waits unseen.
- Choosing an answer. The item's recommended answer is the rerun command
  for `transient` and an SCR or a task edit for `merits`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-570` and `coding-loop/FR-571` (added).

## Metric

- Failed loops left with neither a retry nor an item, per day: 3 on the
  RESHER watch on 2026-11-19 (observed, read from `status`; task 3.1
  counts the week before as `MEASURED <date>`). Target 0.
- Failed loops whose retry converged, per day: no baseline; reported to
  tune `failed_retries`.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Watch` (the triage after the tick reads
  ended loops, the wait line), `Lagrange.Loop.Crashes` (the class reader
  reused), `Lagrange.Loop.Inbox` (the parked item), `Lagrange.Loop.Config`
  (`health: [failed_retries:]`), the `metrics` task.
- Related, not dependencies: `restart-a-loop-that-crashed-on-the-platform`,
  `hold-a-loop-through-a-sign-in-loss`,
  `probe-a-held-stream-and-skip-host-faults` (the host cause classes),
  `retry-a-stalled-change-when-its-base-moves`.
