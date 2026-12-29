## Why

The owner's goal of 2026-11-25: the Lagrange and RESHER loops run with no
orchestrator hand step. The loop cannot say how close it is.
`mix lagrange.loop metrics --weeks 1` printed `2026-W48  wakes per day 0.0`
on 2026-11-25 (`packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex:649`),
and the day rows count turns and waits, not hand steps or stall time. The
lane loopaudit-1125 had to compute the figures by hand from the loop
database (MEASURED, design.md `## Evidence`): 789 hand acts in 7 days, at
most 8.7 h between two of them, 12 % of the closed asks closed by the loop,
0 of 23 park breaker holds lifted by the loop.

## What Changes

- **`coding-loop/FR-887`: `metrics --autonomy` prints the loop's autonomy
  vitals with their targets.** Per repository and in total, over `--days`
  (default 7): hand acts per day and the longest and current stretch with
  none; stalled run hours per day by cause class; the share of asks and of
  holds closed by the loop; the minutes to recover after a host overload,
  a base divergence and a loop process death; and each figure's target
  from the loop settings, marked `!` when missed. `--json` gives the same.

## Non-Goals

- The console view of the vitals; the JSON is what it would read.
- Changing what an act or an ask is.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: ADDED `coding-loop/FR-887`.

## Impact

- `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`: the `--autonomy`
  switch of `metrics`.
- `packages/lagrange_loop/lib/lagrange/loop/vitals.ex` (new): the figures
  from `events`, `items` and `holds`.
- Tests: `packages/lagrange_loop/test/lagrange/loop/autonomy_vitals_test.exs`
  (new).

The app touched is `lagrange_loop`; the module is `Vitals`.

## Consumers

- The orchestrator and the owner on 130.17.17.61, through
  `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`.
  - Cost: three reads of the loop database per call.
  - Escape hatch: the other `metrics` forms are unchanged.

## Metric

| Item | Baseline (MEASURED 2026-11-25) | Target |
|---|---|---|
| Autonomy figures the loop prints | 0 | 9 with targets |
