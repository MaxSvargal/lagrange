## Context

The store's reads filter on `repo_root`, `change`, `task`, `kind`, `loop_id`, `task_run_id`, `state` and `closed_at`; only primary keys were indexed.

## Evidence

- Hand fix on 178, 2026-12-18 16:35Z: five indexes; after them events +3 seq / +195 idx per 100 s, holds +6578 idx, 0 DB timeouts (brief of the lane).
- `packages/lagrange_loop/lib/lagrange/loop/store/event.ex`: `failed_checks_of_task` filters (repo_root, change, task, kind) sorted by seq; `of_loop` (loop_id) and `overflows_of_run`, `refusals_of_run` (task_run_id) sort by seq; `sized_closes_in_repo` and the daily passes in `watch.ex` filter (repo_root, kind, inserted_at).
- `packages/lagrange_loop/lib/lagrange/loop/store/hold.ex`, `item.ex`, `loop.ex`, `task_run.ex`: `active`, `in_repo`, `keyed`, `live`, `of_loop` read actions.
- Readers of old events: `packages/lagrange_loop/lib/lagrange/loop/opening.ex:64` reads metrics of the last 14 days (current and previous week), so events keep 14 days, not the 10 of the hand prune. `status.ex` windows are 20 events of the last days; `stream_cost.ex` reads events since a hold's lift.

## Goals / Non-Goals

Index what the read actions filter on; bound the three tables that grow. No archive file.

## Decisions

- **D1. Index names are the ones made by hand on 178**, so the migration, written with `create_if_not_exists`, is a no-op there.
- **D2. Events keep 14 days, items closed 7, holds lifted 14.** An event of a waiting, running or stalled run stays whatever its age. A closed `digest` item stays: `Inbox.digest/4` reads closed items to send one digest per commit.
- **D3. The prune runs in the watch tick behind a per-day `retention` event**, the pattern of `gate_spend`; it removes with `Ash.bulk_destroy` in the database.
- **D4. Item duplicates.** `Inbox.waits/2` goes through `sync/3`, which opens only a missing key, and `alert/3` opens only when no open item has the key; no per-tick duplicate write was found in these two paths (the source of the 1.3k/hour rows is an open item, probably keys that close and reopen across ticks), so none is stopped here; the closed rows now age out in 7 days.

## Risks / Trade-offs

- [A reader needing more than 14 days of events] -> the window is one constant in `Retention`.
- [Index write cost on events] -> five small indexes on an append table, against 16M seq scans.

## Forward review

### Related changes

- `prune-observability-rollups-from-one-module`: the same once-a-day prune shape for rollups; not reused, its module serves observability's tables.
- Requirement `platform/FR-026` (retention declared on the resource): this change keeps its windows in one `Retention` constant set for the loop store only.

### Options

One-way door: deleting rows is irreversible. Criteria in order: no reader loses a row it reads, the database does the work, the hand indexes stay.

| Option | Cost now | Cost at 10x | Risk | Lines |
|---|---|---|---|---|
| Daily `Ash.bulk_destroy` behind a `retention` event (chosen) | one pass a day | same, bounded by a day's rows | a reader past 14 days | ~80 |
| Extend the hand prune with CSV archives | a host script | archives grow | one more host-only path | ~60 |
| Partition events by day | migration of a live table | drop a partition | schema change on the hot table | ~150 |

Switch if: a reader needs events older than 14 days, or the daily pass takes over 10 s.

### Load and time budget

Five index writes per event insert; one daily pass, measured after the hand fix: +3 seq scans and +195 index scans per 100 s, 0 DB timeouts.

### Complexity

O(d) in a day's rows per pass; O(log n) per indexed read in the table size.

### Resource bounds

No new process: the pass runs in the watch tick; a crash mid-pass leaves rows for the next day's pass.

### Recursion and re-entry

The per-day `retention` event keeps a second tick of the same day from running the pass again; a restarted watch reads it and skips.

### Failure and degraded mode

A failed pass logs and leaves the rows; reads stay correct, only slower, until the next day.

### Security and tenancy

n/a: the loop store holds one loop host's rows; no tenant data and no secret.

### Public interface

A migration with `create_if_not_exists` indexes (a no-op on 178, D1) and a `retention` event kind; read actions keep their shape.

### Observability

The `retention` event carries the rows removed per table; the alarm is DB timeouts above 0 or seq scans on events rising.

### Second and third step

Declare retention on each resource (`platform/FR-026`); at 10x events, partition by day.
