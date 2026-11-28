## Why

`Lagrange.Observability.Fold` (`packages/lagrange_observability/lib/lagrange/observability/fold.ex`) writes rollups a row at a time and can fold one batch twice:

- Each minute row is a read and then an upsert that replaces the row with the sum computed in Elixir (`write/5`, `:233-251`; `merge/2`, `:253-273`). Each touched hour reads every minute row of its hour, up to 60, and replaces the hour row with their sum (`write_hour/4`, `:275-304`). A page of 500 batches costs two statements per minute row and one read per hour.
- The hour row is recomputed from the minute rows that exist. A source's minute rows are pruned after 14 days and its hour rows kept 400. A batch older than the raw retention goes to `fold_late/3` (`:66-84`, from `packages/lagrange_observability/lib/lagrange/observability/ingest.ex:154`) with no upper age, so a batch 15 days late replaces its hour's total with its own points.
- `run/1` reads the page of unfolded batches with no lock (`:30-36`) and marks them folded by id (`mark/1`, `:308-315`). The `observability` queue runs one job per node (`packages/lagrange_observability/lib/lagrange/observability/kernel.ex:6`) and `Workers.Fold` is unique for 60 seconds only (`workers/fold.ex:3`), so on two nodes, or when a run outlasts its minute, two runs read the same batches and both add them.

`Enum.group_by` at `:39` groups the page by source so that a counter's increase is taken in sequence order against the source's previous batch (`previous/2`, `:118-131`); that ordered pass stays in Elixir.

## What Changes

- `Rollup` gains a `:fold` create action: an upsert on `per_minute` that adds `count` and `value`, keeps the least `min` and the greatest `max`, and adds `buckets` element-wise when both have the same length (else the incoming ones), through `atomic_update` with `atomic_ref`, as `Lagrange.Engine.StageToolCount`'s `:record` does (`packages/lagrange_engine/lib/lagrange/engine/stage_tool_count.ex:91-103`). The reporter's `:record` keeps replacing.
- `HourRollup`'s `:record` (its only caller is `Fold`) becomes the same additive upsert on `per_hour`.
- `Fold` sums each page's minute rows into hour rows in memory and writes each tier with one `Ash.bulk_create`. No rollup is read back.
- `run/1` first takes `pg_try_advisory_xact_lock` on one fold key, the raw-SQL way `fold.ex` already writes batches; a run that does not get it folds nothing and answers 0.

## Non-Goals

- Moving the minute fold into SQL. A counter's increase depends on the order of points across batches; an SQL window over `jsonb` payloads would restate `points/1` and `add/3` for no gain over one upsert per page.
- The reporter's writes: `write-a-rollup-flush-in-one-statement`.
- Folding sources in parallel. A per-source `FOR NO KEY UPDATE SKIP LOCKED` on `observability_sources` would make ingest's `:received` update of the source (`ingest.ex:193`) wait for the fold's transaction.
- Retention, partitions and `series/4` (`keep-machine-records-in-day-partitions-and-rollups`): unchanged. Its `observability/FR-018` holds, and folding a batch twice still leaves the rollups as once, through `folded_at`.

## Impact

- `packages/lagrange_observability`: `fold.ex`, `rollup.ex`, `hour_rollup.ex` and their tests, after `prune-observability-rollups-from-one-module` has moved `Fold.prune/1` out of `fold.ex`. No migration: the actions use the existing `per_minute` and `per_hour` indexes.
- A late batch adds to its hour instead of replacing it.

## Consumers

- RESHER: `config/config.exs` starts the observability extension whose fold job writes the rollups its console reads through `series/4`; a late batch no longer shrinks an hour, and a second node no longer doubles one.
  Cost: none, no call change.
  Escape hatch: none needed.
- Axonn: the same fold, as RESHER.
  Cost: none.
  Escape hatch: none needed.
