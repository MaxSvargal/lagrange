## Why

The console's Roadmap forecasts every change from one figure, the
repository's "tokens per change per day" over the loop's turn events
(`apps/lagrange_console/lib/lagrange_console/schedule.ex:122`). Two things
make that figure unusable for a plan:

- It sees only the loop. The turn events (`loop_turn`,
  `packages/lagrange_loop/lib/lagrange/loop/runner.ex:2754`) are written by
  the loop runner, and `task_landed` is written only by the runner too
  (`packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/landed.ex:20`).
  On 2026-11-25, 134 of the 1,090 task ticks that landed on Lagrange main
  since 2026-11-08 (12.3 %) had a loop turn; lanes landed the rest.
- It compares unlike units. A task's `{tokens: N}` is the context the task
  adds to a coder session (`openspec/specs/coder-sessions/spec.md:177`),
  while the spent figure sums input, cache writes, cache reads and output
  of every turn (`apps/lagrange_console/lib/lagrange_console/schedule.ex:19`).
  A median loop task spent 1.62 million tokens that way against markers of
  20,000 to 45,000. The runner already records each task's declared
  estimate and measured size (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2368`),
  but the `loop_outcome` record it sends out drops both
  (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:2802`).

A forecast of when work ends needs a delivery rate that counts every
landed task, per stream, with its spread. The history already holds it:
every task commit carries `Change:` and `Task:` trailers, and the weekly
metrics already fall back to first-parent history
(`packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics.ex:80`).

## What Changes

- **A delivery rate per stream from every landed task (`verification/FR-1419`).**
  `mix gatehouse.openspec.rate [--days N] [--json]` reads the base's
  first-parent history over the last N days (default 28) and counts each
  `Change:`/`Task:` pair once, from a loop or a lane. It attributes the pair
  to its change's `stream:` (archived changes included) and prints per
  repository and per stream: tasks landed per week, the median and the
  20th-percentile weekly rate, the median number of changes landing a task
  on the same day, the open tasks of approved and in-progress changes, and
  the share of landed tasks a loop turn names. A stream with fewer than 10
  landed tasks in the window is marked `thin`.
- **The task outcome carries its estimate and size (`coding-loop/FR-938`).**
  The `loop_outcome` record of a closed task also carries the task's
  declared `estimate`, its measured `size`, its change's `stream` and
  `level`, so an estimate is compared with the quantity it estimates.

## Non-Goals

- Forecasting dates; `forecast-each-change-by-capacity-and-delivery-rate`
  reads this rate.
- Predicting a task's size from similar tasks; the approved
  `estimate-a-task-from-similar-finished-tasks` (`coding-loop/FR-660`) does that.
- Changing how a task's `{tokens: N}` is written or used for rotation.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `verification`: `verification/FR-1419` (added).
- `coding-loop`: `coding-loop/FR-938` (added).

## Metric

`forecast_rate_coverage`, higher: the share of task ticks landed on main
in a week that the rate counts. It is 12.3 % for a rate built from loop
turns (2026-11-25) and should read 100 % from the first week. Falsified if
a week's count differs from `git log --first-parent` trailers by more than
one tick.

## Impact

- `packages/gatehouse_openspec/lib/`: a rate module over the first-parent
  history and a `gatehouse.openspec.rate` Mix task.
- `packages/lagrange_loop/lib/lagrange/loop/runner.ex`: four more figures
  in the `closed` envelope.
