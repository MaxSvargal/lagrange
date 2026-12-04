## Why

`Lagrange.Observability.RollupReporter` (`packages/lagrange_observability/lib/lagrange/observability/rollup_reporter.ex`) flushes each finished minute to `Rollup` and can lose it:

- `flush/2` takes the minute's entries out of its ETS table (`take_before/2`, `packages/lagrange_observability/lib/lagrange/observability/rollup_reporter.ex:182-189`, `:ets.take/2`) before it writes them, and moves the funnel cursor (`funnel_rows/2`, `:227-230`) before it reads the funnel events. A flush that raises between them, a dropped connection for one, loses that minute's counts and its funnel counts: the next flush starts after them. `handle_info(:flush, ...)` only logs the raise (`:87-96`).
- Each row is its own upsert (`Enum.each(rows, &write/1)`, `:52`; `write/1`, `:260-269`).
- The funnel counts read every event of the window and count them in Elixir (`Enum.group_by`, `:238-256`).
- Each flush with funnels writes `:persistent_term` (`:230`), and each write of a key that exists makes every process scan for the old value.

## What Changes

- A flush selects the finished minutes' entries and deletes them only after the write returns. The funnel cursor lives in the reporter's ETS table and moves only after the write. A flush that raises keeps both for the next one; a row the database refuses is still dropped, counted on `[:lagrange, :observability, :reporter]` and logged, as now.
- `:persistent_term` is written once, at `init/1`.
- The rows of a flush go to `Rollup`'s `:record` in one `Ash.bulk_create`.
- The funnel counts are one query grouped by funnel, step and minute, through `Ecto.Query` as `packages/lagrange_observability/lib/lagrange/observability/queue_depth.ex:30-37` does.

## Non-Goals

- The minute aggregation in ETS and `rows/2`'s grouping of a minute's fields (`:191-202`): in memory, one pass, no database.
- `Rollup`'s `:record` semantics: a node's row is still replaced by its node's flush.
- The fold of source batches: `fold-observability-points-with-one-additive-upsert`.

## Impact

- `packages/lagrange_observability`: `rollup_reporter.ex` and `test/lagrange/observability/rollup_reporter_test.exs`. No migration.

## Consumers

- RESHER: `config/config.exs` starts the observability extension whose reporter writes the node's minute rows and funnel counts; a flush that fails no longer drops a minute from its charts and funnels.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same reporter, as RESHER.
  Cost: none.
  Escape hatch: none needed.
