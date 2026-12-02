## Why

Since 2026-12-01 almost every resumed coder turn of both loops ends in
about 1.5 seconds with no model output: the agent never ran. The runner
judges such a turn as if the coder had worked and moved nothing, so the
run ends `stalled` with "the turn moved no line", the stall counts as a
coder park in the stream breaker, and whole streams are held for parks no
agent caused (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2771`;
counts in `## Evidence`).

## Evidence

Read by lane loopanalysis-1202 on 2026-12-02 from `lagrange_loop_dev1`
(`events` of kind `turn` and `verdict`) and the answer units' journals on
the loop host. Not a timed measurement:

- Resumed coder turns (`new_session: false`) with `output: 0`,
  `tool_calls: 0` and `cost_usd: 0`, wall 1.2 to 1.7 s: Lagrange 17 of 17
  on 2026-12-01 and 41 of 45 on 2026-12-02; RESHER 552 of 581 on
  2026-12-01 and 446 of 453 on 2026-12-02. Over 7 days they touched 63
  Lagrange runs (67 turns) and 13 RESHER runs (1003 turns); those runs
  stayed parked about 930 run-hours after their first empty turn.
- Fresh sessions on the same account in the same hours worked (run
  e99057c2: 7386 output tokens).
- The journal of unit `lagrange-answer-020d5b99` ends with
  "** (Mix) Can't continue due to errors on dependencies" and
  "Main process exited, code=exited, status=1/FAILURE": the delivery
  failed in the slot's dependencies before any agent call. Units of
  RESHER run c4acb518 show "Waiting for lock on the build directory"
  before each resume of session `3479d08a`, a session started on
  2026-11-14 on another account.
- "the turn moved no line" stalls: 53 Lagrange and 8 RESHER runs in 7
  days, 29 Lagrange runs on 2026-12-02 alone. The RESHER stream `core`
  was held at share 0.9 on 2026-12-01 18:27Z by runs 8ff98246, e2163d53,
  eafd6ed3, 3a877ecc, 4daf0d04 and 1a59d4d3, all stalled this way; 16
  startable changes have waited on that hold since.
- Mechanism: `judge/8`
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2661`) has no
  clause for a turn the agent never ran; it falls to `ladder/8`, whose
  first clause (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2771`)
  records `stalled`. `coder?/2`
  (`packages/lagrange_loop/lib/lagrange/loop/stream_cost.ex:153`) then
  counts that verdict as a coder park.

## What Changes

- **`coding-loop/FR-1988`: a turn the agent never ran is a harness fault.**
  A coder turn that reports no model output, no tool call and no spend,
  or whose delivery process exited before the agent answered, is recorded
  as a `harness_fault` with class `empty_turn`, never as a `stalled`
  verdict. The runner calls the task once more in a fresh session that
  starts from the run's handoff or closing note; a second empty turn
  parks the run on the harness ask and opens one alert per loop host
  naming the account, the session and the last error line of the
  delivery log. Neither turn enters the stream breaker's window.

## Non-Goals

- Why the delivery's dependencies fail: lane shimdeps-1202 owns the stale
  seat dependencies.
- Turns that ran and edited nothing (`coding-loop/FR-782`, approved
  `name-each-repositorys-mirror-once-and-end-empty-turns`).
- Which park causes hold a stream in general (`coding-loop/FR-715`,
  approved `hold-a-stream-only-for-the-parks-its-agents-caused`); this
  change only keeps empty turns out of the coder's count.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-1988` (added).

## Metric

- Resumed turns per day with no output: 446 of 453 in RESHER on
  2026-12-02. Target: each one recorded `harness_fault` and none
  recorded `stalled`.
- Stream holds whose window holds a stall on an empty turn: 1 (RESHER
  `core`, 2026-12-01). Target 0.
- Probe: a read of the loop store for the last 24 h finds no `verdict`
  event `stalled` whose run's last `turn` event has `output` 0 and
  `tool_calls` 0 (exit 0, read-only).
- Owner: orchestrator.

## Impact

- `packages/lagrange_loop`, app `lagrange_loop`: `Lagrange.Loop.Runner`
  (`judge/8` gains the empty-turn clause and the one fresh retry),
  `Lagrange.Loop.StreamCost` (reads the class), `Lagrange.Loop.Health`
  (the alert).
- No resource, attribute or migration: the class rides in the event's
  data.
