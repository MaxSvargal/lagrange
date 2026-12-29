## Why

`report-every-machine-in-one-shape` receives every machine's batches,
but keeps them as raw rows that nothing expires, reads or aggregates;
the only rollup prunes node rows after 35 days
(`packages/lagrange_observability/lib/lagrange/observability/rollup.ex:16`).
The owner asked on 2026-11-18 whether storage is worth optimizing and
decided against a time-series service: plain PostgreSQL, which the
platform already runs, has to hold a day of raw samples, months of
trends and the current state, and answer a range read fast enough for
a live page. At the expected size (20 sources at 10 s, about 170,000
batches and 170 MB of raw JSON a day; design, Load and time budget)
an unbounded table grows by about 5 GB a month and a 30-day chart
scans all of it.

## What Changes

- **Raw batches live in day partitions** (`observability/FR-017`).
  A batch is kept raw for 7 days by default; expiry drops a whole day,
  with no row-by-row delete.
- **Minute and hour rollups per source** (`observability/FR-018`).
  Every metric point of a batch is folded into the existing per-minute
  `Rollup` under the source's name, and each minute into an hour row;
  minutes are kept 14 days for sources, hours 400 days. A counter is
  folded as its increase, across resets.
- **One range read at the resolution that fits** (`observability/FR-019`).
  A series read over a range answers from raw batches up to 6 hours,
  minutes up to 14 days and hours beyond, at most 2,000 points, and
  names the resolution it used.
- **State is kept current, its history is its events**
  (`observability/FR-020`). A state record replaces its subject's
  current value and appends one change event; state is never stored as
  a time series.
- **Live readers hear about new records** (`observability/FR-021`).
  Each kept batch and each state change is published once, so a page
  updates without polling the database.

## Non-Goals

- TimescaleDB, ClickHouse or any extension or service. The design says
  when to switch.
- The record shape, sources and ingest: `report-every-machine-in-one-shape`.
- The node's own per-minute metrics and their 35-day retention
  (`observability/FR-005`): unchanged; this change adds source rows
  beside them.
- Event retention. Events keep the envelope's policy of
  `record-agent-work-in-one-event-shape` (180 days raw, then weekly
  aggregates).

## Metric

- Bytes kept per source per day across all tiers: target under 10 MB
  once raw batches expire (design, Load and time budget).
- A 30-day series read for one metric of one source: target under
  100 ms at 20 sources (hour rows, about 720 points).
- Rows removed by `DELETE` for expiry: target 0; expiry drops
  partitions.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-017` to `FR-021`.

## Impact

- `packages/lagrange_observability`: a partitioned table migration for
  `Batch`, the fold of batches into `Rollup`, the `HourRollup` and
  `State` resources, `Lagrange.Observability.series/4`, the partition
  and fold jobs on the extension's `crontab/0`, PubSub broadcasts.
- `Lagrange.Observability.Rollup`: its prune keeps node rows 35 days
  and source rows 14 days.

## Consumers

- Lagrange's own loop host and seat: `packages/gatehouse/lib/gatehouse/heavy_run/seat.ex` reads load now and keeps nothing; the console's host page reads its history through `series/4`.
- RESHER: the same reads for its loop host and staging, through the console it deploys.

Cost: one migration with partitions, two resources, one read function, two scheduled jobs.
Escape hatch: a product sets the raw retention to 0 days and reads only rollups, or reads `Batch` with Ash directly.
