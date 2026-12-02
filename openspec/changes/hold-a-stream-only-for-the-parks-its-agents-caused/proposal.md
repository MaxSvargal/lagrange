## Why

The stream breaker (`Lagrange.Loop.StreamCost`,
`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:107`) holds a
whole stream when the share of runs ended by a verdict or a harness
fault passes `park_ceiling` (default 0.3,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:140`), whatever
caused the park. An overloaded host, a missing tool, a dependency or a
person then stops every change of a stream that did nothing wrong, and
only `resume --stream` lifts it.

The approved changes `hold-work-only-for-its-own-cause-and-say-so`
(`coding-loop/FR-442`, `FR-031` modified) and
`probe-a-held-stream-and-skip-host-faults` (`coding-loop/FR-499`) record
park causes and leave host faults out of the window; neither has a
ticked task. This change closes what they leave: a park on an
overloaded host with no verdict row, a window of a few parks, and where
a non-own park goes instead of a hold.

## Evidence

Measured 2026-11-21 on dev1 from the loop database `lagrange_loop_dev1`
(tables `task_runs`, `holds`) and the watch journals:

- Held right now by `park_ceiling` 0.3: Lagrange streams `coding-loop`
  (share 0.4), `loop` (0.6), `testing` (0.4), `runtime` (0.7), `gates`
  (0.4) and `accounts` (0.4).
- RESHER stream `core` was held at share 1.0 while every park in its
  window came from gates on an overloaded dev1 (load 38 on 16 cores).
- RESHER, last 72 h: 59 task runs, 1 converged, 25 failed, 10 stalled,
  4 refused, 15 waiting; 19 of the 35 failed or stalled runs waited on a
  prerequisite (`wait-for-a-prerequisite-on-the-base-without-a-turn`).
- 433 "Waiting for lock on the build directory" lines in 48 h in the
  journals: every loop command from a product checkout takes one build
  lock (fixed in code by `lane/loop-build-lock`); each such wait adds
  harness time a park can be blamed for.
- Read by the orchestrator on 2026-12-02 from the RESHER loop on 130,
  last 24 hours (23 task runs, 1 converged, 17 waiting, 91 failed
  loops): stream `core` was held by `park_ceiling` at share 0.9 while
  the parks in its window were harness faults, not coder parks. Not a
  timed measurement; scenario `coding-loop/FR-715/S4` keeps it.
- Read by lane loopanalysis-1202 on 2026-12-02 from `lagrange_loop_dev1`
  (tables `events`, `holds`, `task_runs`), last 7 days. Not a timed
  measurement:
  - The RESHER `core` hold placed 2026-12-01 18:27Z (share 0.9) holds 16
    startable changes (11, 14, 15, 151, 152, 166, 174, 176, 182, 184, 194,
    195, 202, 207, 216, 239, 242); RESHER started no task run after
    2026-12-01 21:05Z. Its window was filled by runs 8ff98246, e2163d53,
    eafd6ed3, 3a877ecc, 4daf0d04 and 1a59d4d3, each ended `stalled` with
    "the turn moved no line" after a resumed turn that produced 0 output
    tokens in about 1.5 s: the agent never ran, so no coder caused them.
  - `coder?/2` (`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:153`)
    keeps every `stalled` verdict whose data has no `environment`,
    `blocked_kind` or `hold` key, so a stall on an empty turn counts as a
    coder park. 53 Lagrange and 8 RESHER runs stalled that way in 7 days,
    29 Lagrange runs on 2026-12-02 alone.
  - Lagrange tick of 2026-12-02 on base 195ca936: 113 changes held by
    stream `gates` (share 0.5, since 2026-11-29 20:22Z) and 62 by stream
    `loop` (share 0.7, since 2026-11-30 02:02Z); this change is itself in
    stream `loop`, so the hold holds its own fix.
  - Stream holds were lifted by hand 13 times in 10 days (`holds` rows
    with `lifted_by` set to the orchestrator or a person).

## What Changes

- **The window counts only own parks, and enough of them
  (`coding-loop/FR-715`).** The park share reads only runs whose cause
  is `own` (`coding-loop/FR-442`); runs with cause `host`, `harness`,
  `dependency`, `person` or `machine`, and withdrawals of
  `coding-loop/FR-714`, are out of both the count and the window. A park
  recorded while the host's 5-minute load per core was over
  `load_per_core` (default 2.0, `packages/lagrange_loop/lib/lagrange/loop/config.ex:109`) is cause `host` with class `load` even with no verdict
  row. No share is read until the window holds `park_min` own parks
  (default 3). A held stream whose window no longer breaches under this
  reading is lifted at the next tick with a `hold_lifted` row that names
  the share read.
- **A park the agent did not cause goes where it belongs
  (`coding-loop/FR-716`).** A `host` or `harness` park opens or updates
  one steward item per host and class, keyed `host:<host>:<class>`,
  naming the parks and the streams they touched, and closing when the
  steward reads the host healthy; a `dependency` park queues the task
  (`coding-loop/FR-713`); a `person` park keeps its ask. None of them
  places a stream or change hold.

## Non-Goals

- The probe, the cool-off and the hold display of
  `probe-a-held-stream-and-skip-host-faults`.
- The cost half of the breaker (`cost_ceiling`).
- Fixing the host overload; the steward item names it, host roles fix it.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-715` and `coding-loop/FR-716` (added).

## Metric

- Streams held by `park_ceiling` whose window holds fewer than half own
  parks: 7 of 7 holds read on 2026-11-21 (6 Lagrange, 1 RESHER) are to be
  re-read by task 3.1. Target 0.
- Host items opened per day for host and harness parks: no baseline.

## Impact

- `lagrange_loop`: `Lagrange.Loop.StreamCost` (window and minimum),
  `Lagrange.Loop.Config` (`park_min`), `Lagrange.Loop.Steward` (the host
  item), `Lagrange.Loop.Watch` (the lift at tick).
