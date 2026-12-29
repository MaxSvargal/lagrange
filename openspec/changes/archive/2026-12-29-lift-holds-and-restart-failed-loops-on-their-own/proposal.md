## Why

Two kinds of stop in the loop end only by hand.

- `Lagrange.Loop.Spend.same_ask/2`
  (`packages/lagrange_loop/lib/lagrange/loop/spend.ex:44`) holds a change
  when 3 or more of its waiting runs share one ask, and its reason says
  "lift it with mix lagrange.loop resume --change". Nothing re-reads the
  runs afterwards: when they fail, stall or their ask is decided, the
  hold stays.
- A loop that ends `failed` is not started again until
  `resume --change`, even when it failed on the host (a missing agent
  CLI, an overload), not on its merits.

The approved `run-a-task-after-the-tasks-it-builds-on`
(`coding-loop/FR-468`) says the watch lifts a same-ask hold "when fewer
than three runs still wait on its ask", and the approved
`give-every-failed-loop-a-retry-or-a-question` (`coding-loop/FR-570`, on
`land/drafts-1121`) retries a `transient` failed loop after a time
backoff. Neither says what "still wait" reads, and a time backoff
restarts into the same broken host. This change states both.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
(tables `task_runs`, `holds`) and the watch journals:

- Same-ask holds on RESHER changes 151, 152 and 174 outlived their runs:
  every run each hold named was failed, stalled or already decided, and
  the hold stayed until a manual `resume --change`.
- Change 208 failed with "agent CLI not found on PATH" and change 195
  failed under overload (dev1 load 38 on 16 cores); neither restarted
  without `resume --change`.
- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting.
- RESHER runs its loop on its Lagrange pin `f9c5b90d`, 112 commits behind
  Lagrange main, so these rules reach it only when the pin is raised.
- Measured by the orchestrator on 2026-12-06: failed RESHER loops of
  changes 14, 91, 174, 188, 195 and 151 stayed failed for days ("the
  watch does not start it again until resume") after the cause, the
  overload of loop host 130, was gone; the loops had moved to 178 that day.
  One `resume --change` each started them. This is the `load` class of
  `coding-loop/FR-718`; the restart reads the host the loop runs on now.

## What Changes

- **A same-ask hold lifts when its runs no longer wait
  (`coding-loop/FR-717`).** At each tick the watch re-reads every active
  hold placed by `same_ask/2`. A run counts as waiting only while its
  state is `waiting` and its ask has no decision; a failed, stalled,
  withdrawn, converged or answered run does not. When fewer than 3 runs
  of the hold's ask shape still wait, the watch lifts the hold with
  `lifted_by: watch`, closes its `same_ask` item, and logs the counts it
  read. This is how `coding-loop/FR-468` reads "still wait".
- **A loop failed on the host restarts once the host is healthy
  (`coding-loop/FR-718`).** A failed loop whose last error is of class
  `env` (the agent CLI or a declared tool missing, a preflight exit 75),
  `load` (the load per core over `load_per_core` at the failure) or
  `harness` is restarted from its branch at the first steward pass whose
  host check is green: the agent CLI answers its version, the load per
  core has been under `load_per_core` for 10 minutes, and the check host
  answers. The restart counts against `failed_retries` of
  `coding-loop/FR-570`; past it, the loop is parked with one item. A loop
  failed on its merits is not touched.

## Non-Goals

- Holds a person or the orchestrator placed; they lift by their own
  condition (`coding-loop/FR-444`).
- The breaker's stream holds; see
  `hold-a-stream-only-for-the-parks-its-agents-caused`.
- Classifying merits failures; `coding-loop/FR-570` does.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-717` and `coding-loop/FR-718` (added).

## Metric

- Same-ask holds active with fewer than 3 named runs still waiting: 3 on
  RESHER on 2026-11-21 (151, 152, 174). Target 0 after one tick.
- Failed loops of class `env`, `load` or `harness` left without a
  restart past one healthy steward pass: 2 on 2026-11-21 (195, 208).
  Target 0.

## Impact

- `lagrange_loop`: `Lagrange.Loop.Spend` (the re-read and lift),
  `Lagrange.Loop.Watch` (the tick), `Lagrange.Loop.Steward` (the host
  check and the restart), `Lagrange.Loop.Crashes` (the class).
