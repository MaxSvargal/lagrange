# SCR-001: state change events need their own resource, and the contract misses four keys

Status: accepted

Accepted 2026-11-24 by person (owner: apply all proposals)

Recommended: accept; add `StateEvent` and the keys below to `contract.yaml`.

## Trigger

Signature: contract gap
Criterion: `observability/FR-020`, design D4; contract creep on `HourRollup`, `Rollup`, `Batch`, `State`
Iterations affected: 1
Cost to date on this criterion: $0.00

## Current text

Design D4: "When the stored value differs, the same transaction appends
one envelope event `lagrange.state.changed` with `from` and `to` ...
History is a read of those events, kept by the envelope's retention."

`contract.yaml` lists `HourRollup` with only the `record` action and no
primary key, `Rollup.record` without `min` and `max`, `Batch` without a
change to `receive`, and `State` with only `put`.

## Why the loop cannot satisfy it

No store of envelope events exists in Postgres. The envelope of
`record-agent-work-in-one-event-shape` is written to gatehouse's
`events.jsonl`, outside the platform's repo, and a `Batch` needs a source
and expires with the raw retention of 7 days, so neither can hold a
subject's history. The implementation also needs keys the contract does
not claim, and `contract.yaml` is read-only for the lane.

## Fault layer

Contract

## Proposed replacement

Add to `contract.yaml`:

- `Lagrange.Observability.StateEvent`, added, `multitenancy: none` with
  the reason of `State`; attributes `subject_kind` (string), `subject_key`
  (string), `from` (map, nil allowed), `to` (map), `source_id` (uuid, nil
  allowed), `changed_at` (utc_datetime_usec); actions `append` (create,
  accepting all six) and `history` (read with arguments `subject_kind` and
  `subject_key`, oldest first); policies minimum 1. The table is
  `observability_state_events`, indexed on subject and `changed_at`.
- `State`: a `read` action, the `id` primary key, and `put` as an upsert
  on `per_subject` of `value`, `source_id` and `changed_at`, with an
  `at` argument (the record's observed time; now when absent).
- `HourRollup`: a `read` action, and `metric`, `hour`, `node` and
  `tags_key` as its primary key (no `id`); `record` upserts on `per_hour`.
- `Rollup.record` accepts and upserts `min` and `max`.
- `Batch.receive` is a plain create: AshPostgres's upsert reads `xmax`,
  which a partitioned table refuses, so a repeat is refused by the
  `once_per_sequence` identity and the ingest reads it as a replay.

Design D4's event becomes a `StateEvent` row written in the transaction
of `put`. The first value of a subject leaves no event, and an equal
value keeps `changed_at` and `source_id` as they were. A record observed
before the stored `changed_at` keeps the stored row, leaves no event and
is counted as `stale` on `[:lagrange, :observe, :state]`.

## Behavior change?

**YES**

The history of a subject is kept in Postgres with no expiry, not in the
envelope's retention.

## Blast radius

contained
Capabilities affected: observability

## Downstream regeneration required

- [ ] contract.yaml (the resources and keys above)
- [x] design.md D4 reading, implemented in `Lagrange.Observability.State.Put`
- [x] test for `observability/FR-020/S1` (`test/lagrange/observability/state_test.exs`)

## Alternatives considered

- Append to gatehouse's `events.jsonl` through a behaviour callback:
  rejected, the history would sit outside the platform's repo and could
  not be read by `state_history`.
- Keep each change as a record in a `Batch` of the state's source:
  rejected, it expires with the raw retention after 7 days.

## Decision

By: person (owner)
Date: 2026-11-24
Rationale: accept option (a) as the orchestrator chose; StateEvent, the State read and put upsert, the HourRollup read and primary key, Rollup.record min and max and the plain Batch.receive are on main in packages/lagrange_observability, so contract.yaml claims them (keys the contract vocabulary lacks, the primary key and upserts, are comments) and design D4 reads the StateEvent row.
