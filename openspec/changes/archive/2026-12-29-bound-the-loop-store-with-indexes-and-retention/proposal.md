## Why

Owner, 2026-12-18: "optimise and delete the old records". The loop store tables had no index but the primary key, so watches queued on seq scans and `mix lagrange.loop status` hung (`packages/lagrange_loop/lib/lagrange/loop/store/event.ex:1`). Five indexes were created by hand on 178 and 201k of 320k rows were pruned by hand once; this puts both into the platform. Evidence in design.md.

## What Changes

- **`coding-loop/FR-10236`: index the store's reads and prune its tables daily.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: coding-loop/FR-10236 (added).

## Non-Goals

- Archiving deleted rows to a file; the hand prune kept CSV archives, the platform step does not.
- Stopping repeated `wait` and `alert` item writes: not found to be written per tick (see design).

## Metric

- events seq scans 16.85M against 58.9k index scans before the hand indexes; after them +3 seq against +195 idx per 100 s, 0 DB timeouts. Target: the same with a store that stays under 14 days of events.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/store/{event,hold,item,loop,task_run}.ex`: `custom_indexes`; `hold.ex` gains a `destroy` action.
- `packages/lagrange_loop/lib/lagrange/loop/retention.ex`, `watch.ex`: the daily prune.
- `packages/lagrange_loop/test/lagrange/loop/retention_test.exs`: the tests.
