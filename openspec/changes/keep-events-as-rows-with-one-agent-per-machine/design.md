## Context

See proposal.md, Why. The code this builds on is in the lane
`watch-the-platform-from-a-console-app` and its dependencies:

- `Lagrange.Observability.Ingest.keep/5` writes a `Batch` (unique on
  `source_id, seq`) when `Partitions.kept?/2`, else hands the records to
  `Fold.fold_late/3`; event records reach no table of their own.
- `Lagrange.Observability.Records.events/2` and `counts/1` run
  `jsonb_array_elements(b.payload -> 'records')` over every batch with
  `seq >= from` and filter and parse `at` in Elixir.
- `Lagrange.Observability.Agent` tails one `--events` file from an offset
  file, 500 rows per `logs` batch; `seq` is the enqueue time in
  microseconds; it drops a batch answered 400, 413, 415 or 422.
- `Gatehouse.Catches.record/4` writes a run's `gate_step` rows, its
  `step_flake` rows and its `gate_run` row with one shared `at` and the
  gate as `source`; every row has an `id` and a `repo`
  (`Gatehouse.Events.build/4`, `Gatehouse.Events.Context`).
- The `alerting` role installs one `lagrange-observe.service` per
  product under `/etc/<product>/observe.env`, so dev1 runs two agents and
  has two sources, `dev1` and `dev1-resher`, both sampling the host.
- `Sampler.start/0` sets `system_memory_high_watermark` to 1.0, so the
  alarm never fires.

## Goals / Non-Goals

**Goals:** event history for 400 days at an indexed read; a tenth of the
event rows per gate run; one agent and one source per machine; smaller
requests and logs.

**Non-Goals:** a second wire format; changing gatehouse's file; moving
metric counts off raw batches.

## Decisions

### D1. An `observability_events` table written at ingest

`Lagrange.Observability.Event`: source, `event_id`, kind, `at`,
`estimated`, `repo`, `change`, `task`, `lane`, `account`, `data`, the
batch `seq`. Identity on `(source_id, event_id)`; index on `(kind, at)`
and `(repo, kind, at)`. `Ingest` inserts the batch and its events in one
transaction with `ON CONFLICT DO NOTHING` on the identity, on both the
kept and the late path. `event_id` is the envelope `id`, else the first
16 bytes of SHA-256 over the envelope's canonical JSON.

Retention follows `platform/FR-026`: a `:prune` destroy action run by an
AshOban schedule, age from `Config.event_retention_days/0` (400). Ingest
drops an event already past that age.

Alternatives: raise `raw_retention_days` to 30 (13 MB a day becomes
390 MB and every read still decodes payloads); a GIN index over batch
payloads (bounded by raw retention); counts folded into hour rollups
(the pages list individual reds and runs, which counts cannot give).

### D2. A malformed `at` takes the batch's time

The user rule: the event is kept at `seq` as time with `estimated: true`,
as `Records.at/2` does today, and the console shows it. A reader can
tell an estimated time from a real one; nothing is refused.

### D3. Reads are SQL by `(kind, at)`

`Records.events/3` takes kinds, a range and an optional repo and selects
event rows; `counts/1` groups event rows by kind; its metric half stays
as it is. `LagrangeConsole.Reads.events/3` passes the scope down instead
of filtering in Elixir.

### D4. The summary is made by the agent, not by gatehouse

Gatehouse's own readers (`Catches.cheap/3`, `Catches.previous/3`,
`HeavyRun.Seat`, `OpenSpec.Metrics.Defects`, `Events.Import`) read
individual `gate_step` rows from the file. Changing the file would touch
five readers; folding while forwarding touches the agent and two console
modules.

The agent groups rows by `(repo, source, at)`, which one
`Catches.record/4` call shares. Green rows (`ok`, `cached`,
`unaffected`) are held until the group's `gate_run` row; then one
`gate_steps` record is emitted with `data.steps` a list of
`{step, status, count, seconds, wait_s, queued_ms, cpu_s, peak_mb}`,
measured fields present only when a row held them. A green step named by
a `step_flake` row of the group goes individually. The offset advances
only past rows already emitted, so a group cut by a read is re-read next
interval; a group with no `gate_run` after 60 s of its `at` is emitted
without it. The summary id is SHA-256 over the sorted member ids, cut to
16 bytes, so a backfill or replay gives the same id and D1 drops the
repeat.

Gates figures, by source of data (`monitoring-console/FR-012`):

| Figure | Reads |
|---|---|
| runs, passed, cached, unaffected, cache share | summary counts + rows |
| failed, failure share, failed runs list, alone-caught, per catch | rows |
| median, p95 duration | rows + summary `seconds/count` weighted by `count` |
| wall, share of gate time, saved | summary seconds + rows |
| slot wait, CPU, peak memory | summary entry fields + rows |

Delivery's compile time reads the `compile` entries the same way; its
reds read `step_red` and `gate_step` rows, which stay individual.

Alternative: summarize at ingest. The bytes would still travel and the
raw batch would still hold them.

### D5. Live first, then paced backfill

Per file the agent keeps `offset` (live) and `backfill` (`{next, end}`)
in its state directory. With no offset: it scans the file once for the
first row whose `at` is within 24 h of the last row's, sets `offset`
there and `backfill` to `{0, offset}`. With an offset and no `backfill`
key (an agent from before this change): `backfill` becomes
`{0, offset}`. Each interval forwards live rows first, then up to
`--backfill-rate` (1,000) backfill rows, oldest first, then flushes. The
buffer cap (8,640 batches) applies to both; backfill batches are
enqueued only while the buffer holds under half its cap, so an outage
never drops live rows for history.

At dev1's 95,033 rows the backfill takes about 95 intervals, 16 minutes.

Alternative: a 30-day cutoff, replaced by the owner on 2026-11-19 since
it loses history the table can keep.

### D6. One machine agent, several files

`--events` becomes repeatable; the state directory keeps one offset and
backfill per file, keyed by a hash of its path. Host metrics are sampled
once per interval. In `lagrange_host` the agent leaves the per-product
`alerting` role for a machine-level `observe` role: one unit
`lagrange-observe.service`, one env file `/etc/lagrange-observe/observe.env`,
one source named after the inventory host, and an `--events` per
checkout the host's loop and product roles declare
(`lagrange_observe_events_files`, collected from each role's defaults).
On a Mac, `--launchd` prints one LaunchAgent with every `--events`.

Migration on dev1:
1. Converge installs the machine role. Source `dev1` keeps its token
   (`converge_sources/1` keeps an enrolled host); its agent now also reads
   RESHER's file and backfills both.
2. The same converge stops and removes RESHER's per-product agent unit.
3. The release op `observe.merge dev1-resher dev1` moves
   `dev1-resher`'s event rows to `dev1` (`INSERT ... ON CONFLICT DO
   NOTHING`, then delete) and revokes `dev1-resher`. Its raw batches and
   duplicate host rollups stay under the revoked source and expire.
4. `repo` stays on every event, so Gates and Delivery split RESHER from
   Lagrange as before; the host column reads `dev1` for both.

Alternative: discover event files by globbing the checkouts. Converge
already knows every checkout it installs, so it writes them; a glob would
also pick up lane worktrees.

### D7. Gzip in Req and in the ingest's body reader

The agent sets Req's `compress_body: true`; on 415 it resends that batch
plain and keeps a `plain` flag in its state directory for the run.
`Ingest` reads a `content-encoding: gzip` body itself with a streaming
`:zlib` inflate that stops at the limit; the platform's `Plug.Parsers`
for `/observe/v1` passes the raw body through so a compressed body is
not parsed as JSON first.

### D8. One log line per batch

`Ingest` logs one `info` line (source, route, seq, records, bytes,
status) and writes the batch and events with `log: false` on the repo
calls so Ecto prints no parameters. The dev console config needs no
change for it.

### D9. Memory alarm as a gauge

`Sampler.start/0` sets the watermark to `--memory-alarm` (0.9); each
sample reads `:alarm_handler.get_alarms/0` for
`system_memory_high_watermark` and adds `system.memory.alarm`. A gauge
goes through the existing minute and hour rollups, so Machines shades a
span from the rollup max without a new store. The agent logs a change
of the alarm, not its state.

## Risks / Trade-offs

- [A summary loses the order of steps within a run] → no figure reads it;
  the run's `at` is shared anyway.
- [A step whose name repeats in one run] → its entry's count and summed
  seconds keep runs and wall exact; quantiles use the mean of the repeats.
- [The backfill re-sends 7 days of events already ingested] → D1's
  identity makes them no-ops; 16 minutes of extra ingest on dev1.
- [macOS reports cached memory as used, so 0.9 may stay raised on a Mac]
  → the share is an agent option; Machines shows the gauge, not an alert.
- [The merge op runs twice] → the second finds no rows and an already
  revoked source and answers ok.

## Forward review

### Related changes

`mix gatehouse.openspec.related "observe agent events ingest retention gate_step console"`:
extends `report-every-machine-in-one-shape` (`FR-015`, `FR-016`,
`FR-024`), `keep-machine-records-in-day-partitions-and-rollups`
(`FR-017`, `FR-018`) and `watch-the-platform-from-a-console-app`
(`monitoring-console/FR-001`, `FR-004`, `FR-009`); serves
`record-the-delivery-figures-the-console-reads` (`FR-011`, and
`testing/FR-1386`'s cached rows, which D4 folds). `record-each-gate-steps-cpu-time`
adds `cpu_s`, which the summary carries. `platform/FR-026` sets the
prune pattern. None covers events as rows or the machine agent.

### Options

One-way door: a stored table and its identity, and the host topology of
agents and sources.

Criteria, in order: the user sees full windows; reads stay fast at 10x;
no event lost or doubled; least new code.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Events table at ingest + agent summary (chosen) | one resource, agent changes | ~100k rows a year, indexed | identity must match every replay path | ~900 |
| Longer raw retention (reuse `Partitions`) | a config value | 3.9 GB of payloads, every read decodes | slow pages | ~10 |
| Day-partitioned events table (reuse `Partitions`) | partition upkeep | cheap drops | 400 partitions | ~1,100 |

Switch if: the events table passes 5 M rows or a 30-day Gates read
passes 500 ms; then partition it by month.

### Load and time budget

MEASURED 2026-11-19: dev1 Lagrange file 43 MB, 95,033 events; RESHER
0.9 MB, 2,071; one local day of raw batches 13 MB, 1,180 rows. After
D4 about 10,000 event rows for dev1's whole history (2,644 summaries,
2,644 runs, 594 reds, 174 flakes, 3,448 others); at about 1 KB a row
with indexes, 10 MB. A 30-day Gates read selects a few thousand rows by
index, against decoding 7 days of payloads, about 90 MB, today.

### Complexity

Ingest O(records) per batch; reads O(rows in range) by index; the agent
O(rows read) per interval and one O(file) scan per new file.

### Resource bounds

No new process. The agent holds at most one interval's rows plus open
groups (bounded by 60 s of rows); the buffer cap bounds disk. Inflate
stops at the ingest limit.

### Recursion and re-entry

A replay, a resend after a crash between enqueue and offset write, and a
backfill over sent rows all hit D1's identity. The merge op is
idempotent.

### Failure and degraded mode

Ingest down: batches buffer as today, backfill pauses at half the cap.
A malformed row: skipped by the agent as today, never blocks the file.
An events insert that fails rolls back its batch, the agent retries it.

### Security and tenancy

Event rows are operator-read only, like batches (`tenant_isolation`
not isolated, forbid-all policy, operator access). The merge op runs as
a release op on the host, never over HTTP. Logs drop payloads, which can
hold branch names and paths.

### Public interface

`Records.events/3` gains an optional repo; `Lagrange.Observability.events/2`
keeps its shape. New event kind `gate_steps`. Agent switches: repeatable
`--events`, `--backfill-rate`, `--memory-alarm`. An old agent keeps
working against the new ingest (plain JSON, individual rows).

### Observability

`lagrange.ingest.batch` telemetry gains `events` and `duplicate_events`;
the Metrics page lists `gate_steps`; the agent reports
`lagrange.agent.backfill_rows` left per file until it reaches 0.

### Second and third step

Monthly partitions once the switch condition holds. A second product on
a machine adds one `--events` through its role's defaults, no new source.
At 10x rows per run the summary keeps rows per run constant.

## Reuse record

- `Gatehouse.Events` ids: adopted as `event_id`.
- `Gatehouse.Events.Import.live_key/1`: same idea for the file, not
  callable from the platform (layer); D1's digest mirrors it.
- `Lagrange.Observability.Partitions`: not adopted for events (400 day
  partitions for 10 MB); kept for batches.
- `Fold.prune/1` SQL delete: not adopted; `platform/FR-026` asks a
  resource prune action.
- `Agent.count/2` and `put_count/3` offset files: adopted per file.
- `Req` `compress_body`: adopted for gzip.
- `converge_sources/1`: adopted; it already keeps one source per host.
- `:os_mon` `memsup` and `alarm_handler`: adopted for the alarm.
