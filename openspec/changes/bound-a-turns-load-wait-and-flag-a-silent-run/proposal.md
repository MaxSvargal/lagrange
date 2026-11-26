## Why

On 2026-11-25 four Lagrange loop runs and one RESHER run sat 3 to 8 h with
no event (MEASURED, design.md `## Evidence`): c83ba170 silent since 00:48
UTC, 20019fd4 since 03:20, bbbfbe97 since 04:48, 2a3a63ca since 05:24. Each
had started a task and was waiting for a coder turn. A turn that the load
bound does not admit sleeps and asks again with no event and no end
(`packages/lagrange_loop/lib/lagrange/loop/accounts.ex:206`); the load
hold it places is host wide (`packages/lagrange_loop/lib/lagrange/loop/load_admission.ex:44`),
so `status` shows one hold and no run says it waits on it. The slot wait
beside it records `turn_waiting` once (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1930`)
and ends at a bound; the load wait does neither.

Over the 7 days to 2026-11-25 the turn load hold stood 5099 min of 10080,
with episodes of 1047 min (11-23 17:33 to 11-24 11:00 UTC) and 574 min
(still open). A silent run is what the orchestrator then finds by hand.

## What Changes

- **`coding-loop/FR-884`: a turn held by the load bound says so.** The
  first time a turn is not admitted for load, and every 30 min after, the
  run records `turn_waiting` with `source: "load"`, the load and the bound.
- **`coding-loop/FR-885`: the load wait has an end that needs no answer.**
  After `load_wait` (default 7200 s) the run ends `waiting` with reason
  `load`, keeps its task's diff as any park does, and the watch starts it
  again on its own once the load hold lifts; no ask is opened.
- **`coding-loop/FR-886`: a live run with no event for an hour is flagged.**
  The watch opens one `silent` notice for a live run whose last event is
  older than `silent_after` (default 3600 s), naming the last event, its
  age and any hold it waits on; the notice closes itself on the run's next
  event.

## Non-Goals

- The load bound itself (`admit-loop-turns-by-the-loops-own-load`, draft,
  and `admit-coders-and-agents-by-measured-load`, approved).
- A turn already running: FR-884 to FR-886 cover the wait before a turn.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-884`, `coding-loop/FR-885`, `coding-loop/FR-886`.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`: the load branch of
  `take/4` reports and ends.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: the event and the
  `waiting` end with reason `load`.
- `packages/lagrange_loop/lib/lagrange/loop/watch.ex`: the restart on lift
  and the `silent` notice.
- Tests: `packages/lagrange_loop/test/lagrange/loop/load_wait_bound_test.exs`
  and `packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs` (new).

The app touched is `lagrange_loop`; the modules are `Accounts`, `Runner`
and `Watch`.

## Consumers

- The coding loop's runs on 130.17.17.61,
  `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`.
  - Cost: one event per 30 min per held run; a run held past `load_wait`
    gives back its slot and starts again later.
  - Escape hatch: `load_wait: nil` keeps today's unbounded wait;
    `silent_after: nil` turns the notice off.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Longest live run with no event | 480 min (c83ba170) | 60 min, then a notice |
| Runs held by load that needed a hand answer to go on | 41 host-load asks answered by hand in 7 days | 0 |
