## Why

The lane pool admits a waiting lane against the idle cores less what the
lanes in the settle window used. A lane counts one core until its first CPU
report (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:1605`), and the
settle window is 30 s. A browser lane uses little CPU for its first minute,
while it starts its VM and its endpoint, and then several cores once its
Chromium pages run. So the pool admits a burst at the start of a step. That
burst overloads the host a minute later, when no admission can take it
back.

## Evidence

- 2026-11-23, host 217 (16 CPUs), Reelsberry prepush, `test.affected`:
  - The budget line read `lanes 4 (mem-bound ...)`, but seven items started
    side by side in the first admission pass, each with `--max-cases 6`.
  - Every item reported a start overhead of 61 to 101 s.
  - Six items missed their prediction by more than the factor of 2. The
    step's wall time was 1940 s against a bound of 133 s.
- 2026-11-23, host 217: the five-minute load reached 137 on 16 CPUs during
  Reelsberry's browser partitions. The overload reds rerun, which doubled
  the gate time. A Lagrange prepush waited more than 40 minutes on the
  serial heavy seat behind them.
- The operator's direction of the same day: shrink the product suites and
  replace browser tests with LiveView, unit or headless JS tests. That
  removes most of this load at its source. This change keeps the pool from
  overcommitting whatever browser lanes remain.

## What Changes

- A lane in the settle window counts the cores of its granted cases, the
  cores `Gatehouse.Budget.lane_cases/1` was computed from, until its
  report shows it using more than that or the window ends.
- The settle window of a lane is the longest start overhead recorded for
  its directory, and the configured window before any is recorded.

## Non-Goals

- No weighting by test kind: a browser lane is not detected by name.
- No change to the load ceiling or to the memory bound.

## Capabilities

### New Capabilities

- `testing/FR-1492`: a starting lane holds its granted cores through its
  start overhead.

### Modified Capabilities

None.

## Impact

`packages/gatehouse/lib/gatehouse/tests/lanes.ex` (the slot pool's
settling and the settle window) and its admission tests. Products see
fewer lanes at the start of a step and no burst a minute later.

## Metric

On host 217 the five-minute load of a Reelsberry `test.affected` step
stays under 1.5 times its CPUs. It was 137 on 16 CPUs.
