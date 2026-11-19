## Why

The console's Delivery page reads 30-day windows and Gates a week, but
events live only inside raw batches, which expire after 7 days
(`lagrange@8550fda8f:packages/lagrange_observability/lib/lagrange/observability/config.ex:11`,
`observability/FR-017` of `keep-machine-records-in-day-partitions-and-rollups`),
so both pages lose their history. Every read decodes all batch payloads
since the range start in Elixir
(`lagrange@8550fda8f:packages/lagrange_observability/lib/lagrange/observability/records.ex:29`),
and most of what
it decodes is green `gate_step` rows: of 95,033 events in dev1's
Lagrange `events.jsonl` (43 MB, measured 2026-11-19), 88,173 are
`gate_step`. A day of raw batches is 13 MB in the local console
database. The owner approved the scope in chat on 2026-11-19, then
widened it the same day to one agent per machine, gzip, quieter ingest
logs and the memory alarm, and replaced a 30-day first-start cutoff with
a live-first paced backfill.

## What Changes

This builds on the ingest and agent of `report-every-machine-in-one-shape`
(`observability/FR-015`, `FR-016`, `FR-024`) and the batches and rollups
of `keep-machine-records-in-day-partitions-and-rollups` (`FR-017`,
`FR-018`).

- **Events are kept as rows** (`observability/FR-025`): ingest writes
  each event record of a batch to an events table beside the batch,
  once per source and event id, kept 400 days like hour rollups. A late
  batch writes its events too; an event older than the retention is
  dropped; a malformed `at` takes the batch's time and is marked.
- **Event reads and counts use that table** (`observability/FR-026`,
  `monitoring-console/FR-012`): by kind and time in SQL, never by
  decoding batch payloads.
- **Green gate steps travel as one summary per run**
  (`observability/FR-027`): the agent folds a run's `ok`, `cached` and
  `unaffected` `gate_step` rows into one `gate_steps` record; failed,
  warned, skipped, flaky and overload steps stay individual. The events
  file on disk is unchanged. The Gates and Delivery figures stay the
  same (`monitoring-console/FR-012` says which one reads what).
- **Live first, then a paced backfill** (`observability/FR-028`): an
  events file the agent has not read before is sent from its newest day
  first, then the older history in the background, oldest first, at a
  capped rate, until the file's start. An agent that already forwarded a
  file backfills it once, so the new table gets the history the expired
  batches held.
- **One agent per machine** (`observability/FR-029`): one agent and one
  source per machine forward every events file on it and send host
  metrics once. Each event keeps its `repo`. The per-product sources on
  one machine (`dev1`, `dev1-resher`) merge into the machine's.
- **Gzip request bodies** (`observability/FR-030`): the agent compresses,
  the ingest inflates up to its limit.
- **Ingest logs one line per batch, no payload** (`observability/FR-031`).
- **The memory alarm reaches Machines** (`observability/FR-032`,
  `monitoring-console/FR-013`).

## Non-Goals

- Changing what gatehouse writes to `gatehouse/events.jsonl`; its own
  readers (`Gatehouse.Catches.cheap/3`, the heavy seat, metrics) keep
  reading individual rows.
- Moving metric counts on the Metrics page off the raw batches: metrics
  already have rollups; only event counts move.
- Partitioning the events table; one table with a `(kind, at)` index
  until the switch condition in design.md holds.
- A new delivery path: OTLP/HTTP JSON stays the wire format.

## Metric

- Delivery 30-day and Gates 7-day windows on a source older than 7 days:
  from the last 7 days only to the whole window.
- Event rows per gate run forwarded: from about 34 (88,173 `gate_step`
  over 2,644 `gate_run`) to about 2 plus its reds and flakes.
- Gates page read for 7 days on dev1: from decoding every batch since
  the range start to one indexed query; target under 300 ms.
- Observe sources on dev1: from 2 to 1.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `observability`: adds `observability/FR-025` to `FR-032`.
- `monitoring-console`: adds `monitoring-console/FR-012` and `FR-013`
  (the capability is added by `watch-the-platform-from-a-console-app`).

## Impact

- `packages/lagrange_observability`: an events resource and migration,
  `Ingest` writing it, `Records` reading it, `Agent` (several files,
  summary, backfill, gzip, memory alarm), `mix lagrange.observe.agent`
  switches, a source-merge release op.
- `packages/lagrange_host`: the observe agent becomes one machine unit
  listing every checkout's events file, out of the per-product
  `alerting` role.
- `apps/lagrange_console`: Gates, Delivery, Metrics and Machines read
  the new shapes.

## Consumers

- Lagrange's own gates: `packages/gatehouse/lib/gatehouse/catches.ex`
  writes the `gate_step` and `gate_run` rows the agent folds and the
  console's Gates and Delivery pages read as rows.
- RESHER: its loop's events file forwarded by the dev1 machine agent,
  read by the same console.

Cost: one resource with a prune action, the agent's file list, summary and
backfill, gzip in agent and ingest, one release op.
Escape hatch: a reader that ignores `gate_steps` still reads every red
row; an ingest that answers 415 to gzip gets plain JSON from the agent.
