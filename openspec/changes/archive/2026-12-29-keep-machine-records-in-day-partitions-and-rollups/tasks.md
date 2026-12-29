## 1. Day partitions (`observability/FR-017`)

- [x] 1.1 Write `observability/FR-017/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/retention_test.exs`; red with an unpartitioned table. Then replace the `Batch` table with one partitioned by `seq` (design D1): the hand-written migration with a `DEFAULT` partition and a BRIN index per day, the daily partition job on the extension's `crontab/0`, the raw retention in the Config module (default 7), and the skip of raw insert for a batch older than it. Verify S1 and S2, and that S1's log of statements holds no `DELETE`. Oracle: an expiry by `DELETE ... WHERE received_at < ...` passes the row check of S1 and fails its statement check. {tokens: 45000}
  Verify: `retention_test.exs` S1 and S2 pass; S1 drops the two oldest day partitions with no `DELETE` in its statement log.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/partitions.ex -- an expired day goes by `DELETE FROM observability_batches WHERE seq < from` instead of `DROP TABLE`
  Caught-by: packages/lagrange_observability/test/lagrange/observability/retention_test.exs -- "an expired day goes at once": the two oldest day partitions were still attached

## 2. Fold (`observability/FR-018`)

- [x] 2.1 After 1.1, write `observability/FR-018/S1` to `S3` first in `test/lagrange/observability/fold_test.exs`; red with no fold. Then add `:gauge`, `min` and `max` to `Rollup`, `Batch.folded_at`, `HourRollup` with `per_hour`, the minute fold with counter increase and reset, the hour fold, and the prune of source rows at 14 days and hour rows at 400 days (design D2). Verify S1 to S3 and that the existing `Rollup` tests pass unchanged. Oracle: a fold that adds a counter's raw value instead of its increase gives 280 in S2. {tokens: 55000}
  Verify: `fold_test.exs` S1 to S3 pass; `rollup_reporter_test.exs` and `suite_test.exs` pass unchanged.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/fold.ex -- a counter folds its raw value instead of its increase
  Caught-by: packages/lagrange_observability/test/lagrange/observability/fold_test.exs -- "a counter reset is not a negative increase": the minute read 180.0, not 80.0
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/fold.ex -- a late batch folds whether or not its marker was new
  Caught-by: packages/lagrange_observability/test/lagrange/observability/fold_test.exs -- "a late batch sent twice folds once": the minute counted 2, not 1

## 3. Reads and state (`observability/FR-019`, `FR-020`)

- [x] 3.1 After 2.1, write `observability/FR-019/S1` to `S3` first in `test/lagrange/observability/series_test.exs`; red with no `series/4`. Then add `Lagrange.Observability.series/4` with tier choice and the 2,000-point step (design D3). Verify S1 to S3. Oracle: a choice by range alone, without the point count, answers `raw` with 21,600 points in S2. {tokens: 35000}
  Verify: `series_test.exs` S1 to S3 pass.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/series.ex -- the tier is chosen by range alone, without the point count
  Caught-by: packages/lagrange_observability/test/lagrange/observability/series_test.exs -- "too many points move it coarser": the 6-hour read at 1s answered `raw`, not `minute`
- [x] 3.2 After 2.1, write `observability/FR-020/S1` first in `test/lagrange/observability/state_test.exs`; red with no `State`. Then add `State` with `per_subject` and `put`, appending one `lagrange.state.changed` envelope event when the value changes (design D4). Verify S1. Oracle: a `put` that appends on every call leaves three events in S1. {tokens: 25000}
  Verify: `state_test.exs` S1 passes; the events are `StateEvent` rows by SCR-001, not envelope events.
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/state/put.ex -- `put` appends an event on every call
  Caught-by: packages/lagrange_observability/test/lagrange/observability/state_test.exs -- "a repeated state leaves no event": the history held three events

## 4. Live (`observability/FR-021`)

- [x] 4.1 After 3.2, write `observability/FR-021/S1` first in `test/lagrange/observability/live_test.exs`; red with no broadcast. Then broadcast after commit from `Batch.receive` and `State.put` on the two topics, with the PubSub server named in the Config module (design D5). Verify S1. Oracle: a broadcast in `before_action` sends a message for the rejected duplicate in S1. {tokens: 20000}
  Verify: `live_test.exs` S1 passes for the batch topic and the state topic; the fold emits `[:lagrange, :observe, :fold]` (batches, lag seconds) and the partition job `[:lagrange, :observe, :partitions]` (day partitions, default rows), both in the Catalog (design Observability).
  Fault-injection: packages/lagrange_observability/lib/lagrange/observability/live/publish_batch.ex -- the batch is broadcast in `before_action`
  Caught-by: packages/lagrange_observability/test/lagrange/observability/live_test.exs -- "a subscriber hears a batch once": a second message came for the refused duplicate

## 5. Prove

- [x] 5.1 {no-behavior: measurement} After 4.1, with the dev server and the developer Mac reporting for a day, record bytes per source per day for each tier and the time of a 30-day `series/4` read as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 5.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate keep-machine-records-in-day-partitions-and-rollups --strict`. Verify each exits 0. {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
