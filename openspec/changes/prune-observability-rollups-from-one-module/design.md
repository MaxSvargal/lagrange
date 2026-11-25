## Context

`observability/FR-018` (in `keep-machine-records-in-day-partitions-and-rollups`) keeps a source's minute rollups 14 days and its hour rollups 400 days. `observability/FR-005` keeps the node rollups `RollupReporter` writes, and `Rollup` prunes those at 35 days. The mechanisms grew where each requirement landed, so the ages and the deletes are spread over `Rollup`, `Fold` and the `Observability` facade.

## Evidence (MEASURED 2026-11-24)

Read at `origin/main` 526adf831.

| What | Where | Value |
|---|---|---|
| Minute rollup age, every node | `rollup.ex:16`, `@retention_days 35`, used by `prune_cutoff/0` at `:20` and the `:prune` default at `:154` | 35 days |
| Scheduled prune of minute rollups | `rollup.ex:47-50` (`schedule :prune, "53 3 * * *"`), `:160-163` (`:prune_expired` runs `Lagrange.Resource.Actions.Prune`) | daily |
| Source minute rollup age | `packages/lagrange_observability/lib/lagrange/observability/fold.ex:18`, `@source_minutes_days 14` | 14 days |
| Hour rollup age | `packages/lagrange_observability/lib/lagrange/observability/fold.ex:19`, `@hour_days 400` | 400 days |
| Source minute prune | `packages/lagrange_observability/lib/lagrange/observability/fold.ex:90-104`, `Ash.bulk_destroy!(:prune, ...)` filtered to `node in ^names` of every `Source` | hourly |
| Hour rollup prune | `packages/lagrange_observability/lib/lagrange/observability/fold.ex:106-109`, raw `DELETE FROM observability_hour_rollups WHERE hour < $1` | hourly |
| Caller of `Fold.prune/0` | `workers/partitions.ex:12` | 1 |
| `Observability.prune_rollups/1` | `packages/lagrange_observability/lib/lagrange/observability/observability.ex:117-131`, the same bulk destroy as `packages/lagrange_observability/lib/lagrange/observability/fold.ex:98-103` with no node filter | 1 caller, a test |
| Tests of `Fold.prune/1` | `git grep -n 'Fold.prune' packages/lagrange_observability/test` | 0 |
| Ages in `Config` | `packages/lagrange_observability/lib/lagrange/observability/config.ex:11` (`raw_retention_days`, 7) | 1 of 4 |

Product use: `Lagrange.Observability` is named by Axonn (3 production and 4 test references, `openspec/changes/state-the-public-surface/named.tsv`). That is why `prune_rollups/1` keeps its signature. RESHER names none of these modules (`git -C /srv/git/resher.git grep -n prune_rollups HEAD`: no hit).

## Target interface

```elixir
defmodule Lagrange.Observability.Retention do
  @moduledoc tier: :internal

  @spec rollup_days() :: pos_integer()          # 35, today's Rollup @retention_days
  @spec source_minute_days() :: pos_integer()   # 14, today's Fold @source_minutes_days
  @spec hour_days() :: pos_integer()            # 400, today's Fold @hour_days

  @spec cutoff(pos_integer(), DateTime.t()) :: DateTime.t()
  def cutoff(days, now \\ DateTime.utc_now())

  @spec prune_minutes(DateTime.t(), [String.t()] | :all) :: :ok
  def prune_minutes(cutoff, nodes)

  @spec prune(DateTime.t()) :: :ok
  def prune(now \\ DateTime.utc_now())
end
```

- `prune/1` is today's `Fold.prune/1` body: read the source names, `prune_minutes(cutoff(source_minute_days(), now), names)`, then the hour `DELETE` at `cutoff(hour_days(), now)`.
- `prune_minutes/2` is the one bulk destroy of `Rollup :prune`, with `node in ^names` when given names and no filter for `:all`.
- `Rollup.prune_cutoff/0` becomes `Retention.cutoff(Retention.rollup_days())`.
- `Observability.prune_rollups(older_than_days: n)` becomes `Retention.prune_minutes(Retention.cutoff(n), :all)`.
- `Workers.Partitions.perform/1` calls `Retention.prune()` in place of `Fold.prune()`.

## Decisions

- **D1. Ages as functions, not config.** Making them configurable is what `platform/FR-026` asks, but it adds options to a package whose `options.ceiling` is 0 and changes what an environment can set. This change only names them in one place, so that follow-up is a one-module edit.
- **D2. The raw SQL delete stays.** `HourRollup` declares no `:prune` action. Adding one changes a resource, which belongs with the `FR-026` follow-up.
- **D3. Keep `prune_rollups/1`.** It is public (`packages/lagrange_observability/api.snapshot:28`) and a product may call it. It becomes a one-line delegate.

## Reuse record

- `Lagrange.Resource.Actions.Prune` (`packages/lagrange_resource/lib/lagrange/resource/actions/prune.ex`): already used by `Rollup :prune_expired` and kept. It prunes one resource at one age, so it cannot hold the node-filtered 14-day prune without a new option.
- `Lagrange.Observability.Partitions`: owns the raw-batch day partitions (`packages/lagrange_observability/lib/lagrange/observability/partitions.ex:20`, `:111`) and reads its age from `Config`. Not merged, because partitions are dropped, not deleted by rows.
- `Lagrange.Observability.Config`: holds the one configurable age and stays as it is (D1).

## Risks

- A slip in the cutoff arithmetic. `Fold` uses `DateTime.add(now, -days, :day)` and `Rollup` uses `DateTime.add(DateTime.utc_now(), -days, :day)`. `Retention.cutoff/2` uses the same call, and task 1.1 pins both boundaries.
