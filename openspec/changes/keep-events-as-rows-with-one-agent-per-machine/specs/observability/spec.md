## ADDED Requirements

### Requirement: `observability/FR-025` - every event record is kept as a row for as long as hour rollups

The ingest SHALL write each event record of a batch it accepts as one event row with its source, kind, time, dimensions and data, in the same transaction as the batch, whether or not the batch itself is kept raw. An event SHALL be kept once per source and event id: the envelope's `id`, else a digest of the envelope, so a replayed or re-sent record writes no second row. An event row SHALL be kept 400 days by its time and pruned after, and an event whose time is already past that age SHALL be dropped at ingest while the rest of its batch is kept. An event whose `at` is missing or unreadable SHALL be kept at its batch's time and marked as estimated, never refused (design D2).

#### Scenario: a replayed batch writes no duplicate events {#observability/FR-025/S1}
- **GIVEN** a batch of sequence 41 holding 3 event records
- **WHEN** the source sends it twice, and then sends a new batch of sequence 42 holding the same 3 records
- **THEN** every answer is 200 and the source has 3 event rows

#### Scenario: events outlive their raw batch {#observability/FR-025/S2}
- **GIVEN** a `gate_run` event received 20 days ago, whose raw batch has expired with its day partition
- **WHEN** the events of kind `gate_run` of the last 30 days are read
- **THEN** that event is read with its source, `repo` and data

#### Scenario: a late batch keeps its events and drops the expired one {#observability/FR-025/S3}
- **GIVEN** a batch whose sequence is older than the raw retention, holding one event of 10 days ago and one of 401 days ago
- **WHEN** it is received
- **THEN** the answer is 200, the 10-day-old event is a row, the 401-day-old one is not, and no raw batch is kept

#### Scenario: a malformed time is kept at the batch's time {#observability/FR-025/S4}
- **GIVEN** a batch of sequence time 12:00:00 holding an event whose `at` is `yesterday`
- **WHEN** it is received
- **THEN** the event row's time is 12:00:00 and it is marked estimated

### Requirement: `observability/FR-026` - events and their counts are read from the rows by kind and time

Reading the events of given kinds in a range, optionally of one repository, and the count and last time of each event kind in a range SHALL select event rows by kind and time and SHALL NOT read raw batches. The events SHALL come oldest first, each with its source, kind, time, dimensions and data.

#### Scenario: a read touches only the kinds asked for {#observability/FR-026/S1}
- **GIVEN** in the last day 1,000 `gate_steps` events and 5 `step_red` events of repository `lagrange` and 2 `step_red` of `resher`
- **WHEN** the `step_red` events of the last day of `lagrange` are read
- **THEN** 5 events are answered oldest first, and the query plan reads the `(kind, at)` index, not the batches

#### Scenario: counts reach past the raw retention {#observability/FR-026/S2}
- **GIVEN** 4 `gate_run` events 10 days ago and 1 today, with the raw batches of 10 days ago expired
- **WHEN** the event counts of the last 30 days are read
- **THEN** `gate_run` reads count 5 with today's event as its last time

### Requirement: `observability/FR-027` - the agent sends a run's green steps as one summary

The agent SHALL send the `gate_step` rows of one gate run whose status is `ok`, `cached` or `unaffected` as one `gate_steps` event, at the run's time, holding per step and status its count, its summed seconds and the step's measured fields (slot wait, CPU seconds summed, peak memory as the maximum). A step whose status is anything else, and a green step with a `step_flake` row in the same run, SHALL be sent as its own row, as SHALL every other event kind. The summary's id SHALL be derived from the ids of the rows it holds, so sending the same rows again gives the same id. The events file SHALL stay as gatehouse wrote it.

#### Scenario: a green run is two records {#observability/FR-027/S1}
- **GIVEN** a run of 33 steps, 30 `ok` and 3 `cached`, followed by its `gate_run` row
- **WHEN** the agent forwards them
- **THEN** it sends one `gate_steps` event with 33 step counts in total and one `gate_run` event, and no `gate_step` event

#### Scenario: a red and a flaky step stay individual {#observability/FR-027/S2}
- **GIVEN** a run where `credo` failed, `dialyzer` passed with a `step_flake` row, and 20 steps passed
- **WHEN** the agent forwards the run
- **THEN** it sends `gate_step` events for `credo` and `dialyzer`, the `step_flake` event, one `gate_steps` event for the 20 steps and the `gate_run` event

#### Scenario: a run cut by the read is summarized once {#observability/FR-027/S3}
- **GIVEN** a run whose first 10 green steps are in the file when the agent reads it and whose other steps and `gate_run` are appended before the next read
- **WHEN** the agent reads twice
- **THEN** it has sent one `gate_steps` event holding every green step of the run

### Requirement: `observability/FR-028` - a new events file is sent live first, then its history at a capped rate

When the agent meets an events file it has no position for, it SHALL forward the file's rows of the 24 hours before its last row first and keep forwarding new rows from there, and SHALL send the older rows in the background, oldest first, at no more than its backfill rate per interval (1,000 rows by default), until it reaches the file's start. An agent that already holds a position for a file without a finished backfill SHALL backfill the rows before that position once. The backfill position SHALL survive a restart, and live rows SHALL never wait for backfill.

#### Scenario: pages fill before the history is sent {#observability/FR-028/S1}
- **GIVEN** an events file of 95,000 rows of which 800 are from the last day, and a backfill rate of 1,000 rows
- **WHEN** the agent runs its first interval
- **THEN** the first batches sent hold those 800 rows, and at most 1,000 older rows are sent in that interval

#### Scenario: the backfill ends at the file's start, oldest first, across a restart {#observability/FR-028/S2}
- **GIVEN** a backfill of 3,000 rows at a rate of 1,000
- **WHEN** the agent runs one interval, restarts, and runs three more
- **THEN** the older rows are each sent once, oldest first, and the fourth interval sends no backfill row

#### Scenario: an upgraded agent backfills what it sent before {#observability/FR-028/S3}
- **GIVEN** an agent whose position in a file is its end from an earlier version, with no backfill recorded
- **WHEN** it runs until its backfill ends
- **THEN** every row of the file has been sent once more, and the ingest holds each event once

### Requirement: `observability/FR-029` - one agent per machine forwards every events file on it under one source

One agent SHALL run per machine under that machine's single source. It SHALL take any number of events files, keep a position and backfill per file, and send host metrics once per interval however many files it forwards. Each forwarded event SHALL keep the `repo` its row names. Merging a source into another SHALL move its event rows to the other source, skipping those the other already holds, and revoke it; its raw batches and rollups SHALL stay readable under it until they expire.

#### Scenario: two repositories on one machine are one source {#observability/FR-029/S1}
- **GIVEN** an agent on `dev1` given the events files of `lagrange` and `resher`
- **WHEN** one row is appended to each and one interval passes
- **THEN** one source `dev1` receives one host sample and both events, one with `repo` `lagrange` and one with `repo` `resher`

#### Scenario: a per-product source merges into the machine's {#observability/FR-029/S2}
- **GIVEN** source `dev1-resher` with 50 event rows, 10 of which source `dev1` also holds after its backfill
- **WHEN** `dev1-resher` is merged into `dev1`
- **THEN** `dev1` holds the 50 events once each, `dev1-resher` holds none and is revoked, and its token is refused

### Requirement: `observability/FR-030` - request bodies travel gzip-compressed

The agent SHALL send each batch gzip-compressed with `content-encoding: gzip`, and SHALL resend a batch uncompressed and stop compressing when the ingest answers 415. The ingest SHALL accept a gzip body and a plain one, SHALL apply its size limit to the inflated body, and SHALL answer 413 naming the limit when the body inflates past it.

#### Scenario: a gzip batch is kept like a plain one {#observability/FR-030/S1}
- **GIVEN** the same batch sent once plain with sequence 1 and once gzip-compressed with sequence 2
- **WHEN** both are received
- **THEN** both answers are 200 and the two kept batches hold equal records

#### Scenario: a body that inflates past the limit is refused {#observability/FR-030/S2}
- **GIVEN** an ingest limit of 1 MB
- **WHEN** a source sends a 20 KB gzip body that inflates to 50 MB
- **THEN** the answer is 413 naming the limit, after inflating no more than the limit

#### Scenario: an ingest without gzip still gets the batch {#observability/FR-030/S3}
- **GIVEN** an ingest that answers 415 to a compressed body
- **WHEN** the agent sends a batch
- **THEN** the batch is kept from its uncompressed resend, and no batch is dropped

### Requirement: `observability/FR-031` - the ingest logs a batch as one line without its records

The ingest SHALL log each batch it answers as one line with the source name, route, sequence, record count, body bytes and answer status, and SHALL NOT log a record, a payload or the parameters of the queries that write them, at any log level.

#### Scenario: a debug log holds no payload {#observability/FR-031/S1}
- **GIVEN** the log level `debug` and a batch of 500 event records, one holding the text `marker-7f3a`
- **WHEN** it is received
- **THEN** the log holds one line for the batch with its source, sequence, `500` and `200`, and no line holds `marker-7f3a`

### Requirement: `observability/FR-032` - the agent reports its machine's memory alarm

The agent SHALL set the system memory alarm to a configured share of total memory (0.9 by default) and SHALL send `system.memory.alarm` each interval, 1 while the alarm is raised and 0 otherwise. It SHALL log the alarm once when raised and once when cleared, not every interval.

#### Scenario: a raised alarm is a metric {#observability/FR-032/S1}
- **GIVEN** an agent whose memory alarm is raised during its second interval and cleared during its fourth
- **WHEN** five intervals pass
- **THEN** `system.memory.alarm` reads 0, 1, 1, 0, 0, and the log holds one raise line and one clear line
