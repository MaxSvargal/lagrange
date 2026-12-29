## Context

See proposal.md, Why. `report-every-machine-in-one-shape` stores each
received batch as one `Batch` row (`source_id`, `seq`, `received_at`,
`payload`). `Lagrange.Observability.Rollup` already keeps one row per
metric, minute, node and tag set, written by `RollupReporter` with an
upsert on `per_minute`, and prunes itself after 35 days through an
AshOban trigger. Its `kind` has no gauge with min and max, and nothing
reads a range of it except the admin kit's observability page.

## Goals / Non-Goals

**Goals:** bounded storage per source; a range read fast enough for a
live chart; current state without a sampled series; live updates
without polling.

**Non-Goals:** a query language, downsampling of events, a new
database or extension.

## Decisions

### D1. Batches are partitioned by day on `seq`

A batch's `seq` is its creation time in Unix microseconds (the agent's
rule in `report-every-machine-in-one-shape`, design Risks; a sender
without the header gets the receive time). The migration creates
`observability_batches` as `PARTITION BY RANGE (seq)` with one
partition per UTC day of creation and a BRIN index on `seq` in each,
so the `once_per_sequence` unique index on `(source_id, seq)` holds the
partition key as PostgreSQL requires, and a retry lands in the same
partition as its first send. A daily job (the extension's `crontab/0`)
creates the next two days' partitions and drops those past the
retention with `DROP TABLE`, so expiry is one catalog change, not a
`DELETE`. A buffered batch created before the oldest kept day has no
partition: it is folded and then not inserted (FR-017/S2).

Ash keeps reading and writing `Batch` as one table; partitions are
invisible to it. The migration is hand-written SQL in
`priv/repo/migrations` beside the generated ones.

Alternative: partition on `received_at`. Rejected: the unique index
would need `received_at`, and a retry across midnight would be kept
twice. Alternative: a time-based `DELETE` (the `Rollup` prune).
Rejected for raw rows: 1.2 million rows a week at 20 sources makes
vacuum the largest write.

### D2. Fold into `Rollup` under the source's name, and into hours

A fold job takes the batches not yet folded (a `folded_at` column,
null until folded) in sequence order per source, and for each metric
point upserts the `Rollup` row of its minute with `node` set to the
source's name. A new kind `:gauge` keeps `min`, `max`, `value` (sum)
and `count`; sums and histograms use the existing `:sum` and
`:distribution`. A monotonic counter keeps its last point per source
and attribute set in the fold's state row, and folds the increase; a
decrease folds the new value (FR-018/S2).

Idempotence: a batch is folded inside one transaction that sets its
`folded_at`, so a second run skips it (FR-018/S3). The hour fold reads
closed minutes and upserts `HourRollup` with `per_hour`; recomputing an
hour from its minutes gives the same row.

The prune keeps node rows 35 days (`observability/FR-005`, unchanged)
and rows whose node is an enrolled source 14 days. `HourRollup` prunes
after 400 days.

Alternative: a separate `SourceRollup` resource. Rejected: one table
and one reader serve both the node's own metrics and every source's.

### D3. `series/4` picks the tier

`Lagrange.Observability.series(metric, source, range, opts)` returns
`%{resolution: :raw | :minute | :hour, points: [...]}`. It starts at
the finest tier the range allows (raw up to 6 h, minute up to 14 d,
hour beyond) and moves one tier coarser when the expected point count
(range divided by the source's interval for raw, by 60 s for minutes)
passes 2,000. Raw reads unnest the batch payload in SQL for the one
metric asked. An unknown metric or a silent source answers an empty
list with its resolution.

### D4. State is a row per subject, its history is events

A state record upserts `State` on `per_subject` (`subject_kind`,
`subject_key`). When the stored value differs, the same transaction
appends one `StateEvent` row with `from` and `to`
(`observability_state_events`); the first value of a subject leaves no
event, and an equal value keeps `changed_at` and `source_id` as they
were. A record observed before the stored `changed_at` keeps the stored
row, leaves no event and is counted as `stale` on
`[:lagrange, :observe, :state]`. History is the `history` read of
`StateEvent`, kept in Postgres with no expiry: the envelope's
`events.jsonl` lives outside the platform's repo and a `Batch` expires
with the raw retention of 7 days (SCR-001).

### D5. Publish after commit

After the transaction that keeps a batch or changes a state commits,
the action's `after_transaction` hook broadcasts on Phoenix.PubSub:
`"observe:source:<id>"` with `{:batch, source_id, seq}` and
`"observe:state:<kind>"` with `{:state, key, from, to}`. A duplicate
batch is rejected by the identity before commit, so it is never
published twice (FR-021/S1). The pubsub server is the host app's,
named in the Config module.

## Risks / Trade-offs

- [The fold lags behind ingest under a burst] → it reads in pages of
  500 batches; `series/4` on raw tier still answers the last 6 hours
  directly from batches.
- [A partition is missing because the daily job did not run] → the
  migration also creates a `DEFAULT` partition, so an insert never
  fails; the job moves its rows on the next run and an alert rule
  fires when the default partition is not empty.
- [Counter state lost] → the first point after a loss folds as a
  reset; one minute may under-count by the increase since the last
  point.

## Forward review

### Related changes

- `report-every-machine-in-one-shape` (draft): defines `Source` and
  `Batch`; this change depends on it.
- `record-agent-work-in-one-event-shape` (approved): owns event
  retention; state change events use its envelope.
- `keep-orchestration-state-in-one-store` (approved): keeps loop state
  in its own store. `State` here is for observed facts from sources,
  not loop control; the console reads both.
- `watch-the-platform-from-a-console-app` (draft): the reader of
  `series/4` and the topics.

### Options

One-way door: the partition key and tier boundaries, once data exists.

Criteria, in order: no new service; bounded bytes per source; reads
under 100 ms.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Native partitions + Rollup tiers | one SQL migration, fold job | same, more partitions | hand-written migration | ~700 |
| TimescaleDB hypertables + continuous aggregates | extension on every host | same | an extension the hosts and CI do not have | ~300 + roles |
| One table, `DELETE` prune | none | vacuum dominates writes | bloat | ~200 |
| Choice: native partitions + Rollup tiers | | | | |

Switch if: a 30-day read of one metric passes 500 ms at measured load,
or raw batches pass 2 GB a day; then measure TimescaleDB on the dev
server.

### Load and time budget

20 sources at 10 s: 172,800 batches a day, about 4 KB each, 700 MB a
day raw before TOAST compression (about 170 MB after), 1.2 GB a week.
Minute rows: 12 metrics × 20 sources × 1,440 = 345,600 a day, 4.8
million over 14 days, about 1 GB. Hour rows: 5,760 a day, 2.3 million
over 400 days. Per source per day after raw expiry: about 3 MB.

### Complexity

Fold O(points). `series/4` O(points returned) on the per_minute and
per_hour indexes; raw reads scan at most 6 hours of one source's
batches through BRIN on `seq`.

### Resource bounds

Two cron jobs (partitions daily, fold every minute), no process per
source. The fold holds one transaction per batch page.

### Recursion and re-entry

The fold writes `Rollup` rows directly, not through telemetry, so it
does not measure itself into the reporter.

### Failure and degraded mode

Fold down: raw reads still work for 6 hours, charts past that show a
gap, which the fold fills when it resumes. PubSub down: pages fall
back to their periodic refresh.

### Security and tenancy

Platform records, `isolated?(false)` with a reason, as `Rollup`. No
new route.

### Public interface

New: `Lagrange.Observability.series/4`, `HourRollup`, `State`, the
two PubSub topics. Changed: `Rollup.kind` gains `:gauge`, `Rollup`
gains `min` and `max`; existing rows keep null in both.

### Observability

`lagrange.observe.fold_lag_seconds`, `lagrange.observe.partitions`
and the default partition row count, through the existing reporter.

### Second and third step

The console reads `series/4` and the topics. Later, the weekly report
can read hour rows instead of scanning events.

## Reuse record

- `Lagrange.Observability.Rollup` and its `per_minute` upsert: adopted,
  extended with `:gauge`, `min`, `max`.
- The AshOban prune trigger on `Rollup`: adopted, with a second
  retention for source rows.
- `Lagrange.Extension.crontab/0`: adopted for the partition and fold
  jobs.
- `Phoenix.PubSub` (already a dependency of the host app): adopted.
- `pg_partman`: not adopted; an extension the hosts do not have, for
  two statements a day.
