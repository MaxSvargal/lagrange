## Why

Observability's minute and hour rollups are pruned by three mechanisms with three hard-coded ages, and two of them write the same table:

- `Lagrange.Observability.Rollup` deletes every minute rollup older than 35 days through its `:prune_expired` schedule (`packages/lagrange_observability/lib/lagrange/observability/rollup.ex:16-20`, `:47-50`, `:149-163`).
- `Lagrange.Observability.Fold.prune/1` deletes the minute rollups of enrolled sources older than 14 days with an Ash bulk destroy. It also deletes hour rollups older than 400 days with a raw SQL `DELETE` (`packages/lagrange_observability/lib/lagrange/observability/fold.ex:18-19`, `:86-111`). It runs hourly from an Oban worker (`workers/partitions.ex:10-13`).
- `Lagrange.Observability.prune_rollups/1` repeats the same bulk destroy with a caller's age (`packages/lagrange_observability/lib/lagrange/observability/observability.ex:120-134`). Its only caller is a test (`test/lagrange/observability/rollup_reporter_test.exs:130`). `git grep prune_rollups` finds 4 lines: its `@spec` and `def`, its `api.snapshot` row, and that test.

Only the raw-batch age, 7 days, is in `Lagrange.Observability.Config` (`packages/lagrange_observability/lib/lagrange/observability/config.ex:11`). The 35, 14 and 400 sit in three module attributes. The fold module, whose job is folding points, also owns deletion. No test covers `Fold.prune/1`: `git grep -n 'Fold.prune' packages` finds only the worker.

## What Changes

- **One home for the ages and the prunes.** `Lagrange.Observability.Retention` (internal) holds the three ages as functions and the two prunes. `Rollup.prune_cutoff/0`, the Partitions worker and `Observability.prune_rollups/1` call it.
- `Fold` keeps folding only. `Fold.prune/1` moves to `Retention.prune/1` unchanged: same queries, same ages, same schedule.
- `Observability.prune_rollups/1` keeps its name, arity and answer, and delegates to `Retention`.
- A characterization test pins what the hourly prune deletes today before anything moves.

## Non-Goals

- Making the ages configurable, or moving the hourly prune onto resource `:prune` actions with their own schedules. Both are what `platform/FR-026` asks of a resource whose rows expire, and both change behaviour (a new config surface, new timing), so they belong to a change of their own.
- Changing any age, schedule or query.
- Events retention. `keep-events-as-rows-with-one-agent-per-machine` adds an events table with its own age; if this change lands first, that change can name its age in `Retention` too.

## Impact

- `packages/lagrange_observability`: a new `retention.ex`, plus `fold.ex`, `rollup.ex`, `observability.ex` and `workers/partitions.ex`.
- `api.snapshot` is unchanged: `prune_rollups/1` stays, and `Retention` is `@moduledoc tier: :internal`.
- No migration, resource attribute, action or schedule changes.
