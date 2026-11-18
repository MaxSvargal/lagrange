## 1. Day partitions (`observability/FR-017`)

- [ ] 1.1 Write `observability/FR-017/S1` and `S2` first in `packages/lagrange_observability/test/lagrange/observability/retention_test.exs`; red with an unpartitioned table. Then replace the `Batch` table with one partitioned by `seq` (design D1): the hand-written migration with a `DEFAULT` partition and a BRIN index per day, the daily partition job on the extension's `crontab/0`, the raw retention in the Config module (default 7), and the skip of raw insert for a batch older than it. Verify S1 and S2, and that S1's log of statements holds no `DELETE`. Oracle: an expiry by `DELETE ... WHERE received_at < ...` passes the row check of S1 and fails its statement check. {tokens: 45000}

## 2. Fold (`observability/FR-018`)

- [ ] 2.1 After 1.1, write `observability/FR-018/S1` to `S3` first in `test/lagrange/observability/fold_test.exs`; red with no fold. Then add `:gauge`, `min` and `max` to `Rollup`, `Batch.folded_at`, `HourRollup` with `per_hour`, the minute fold with counter increase and reset, the hour fold, and the prune of source rows at 14 days and hour rows at 400 days (design D2). Verify S1 to S3 and that the existing `Rollup` tests pass unchanged. Oracle: a fold that adds a counter's raw value instead of its increase gives 280 in S2. {tokens: 55000}

## 3. Reads and state (`observability/FR-019`, `FR-020`)

- [ ] 3.1 After 2.1, write `observability/FR-019/S1` to `S3` first in `test/lagrange/observability/series_test.exs`; red with no `series/4`. Then add `Lagrange.Observability.series/4` with tier choice and the 2,000-point step (design D3). Verify S1 to S3. Oracle: a choice by range alone, without the point count, answers `raw` with 21,600 points in S2. {tokens: 35000}
- [ ] 3.2 After 2.1, write `observability/FR-020/S1` first in `test/lagrange/observability/state_test.exs`; red with no `State`. Then add `State` with `per_subject` and `put`, appending one `lagrange.state.changed` envelope event when the value changes (design D4). Verify S1. Oracle: a `put` that appends on every call leaves three events in S1. {tokens: 25000}

## 4. Live (`observability/FR-021`)

- [ ] 4.1 After 3.2, write `observability/FR-021/S1` first in `test/lagrange/observability/live_test.exs`; red with no broadcast. Then broadcast after commit from `Batch.receive` and `State.put` on the two topics, with the PubSub server named in the Config module (design D5). Verify S1. Oracle: a broadcast in `before_action` sends a message for the rejected duplicate in S1. {tokens: 20000}

## 5. Prove

- [ ] 5.1 {no-behavior: measurement} After 4.1, with the dev server and the developer Mac reporting for a day, record bytes per source per day for each tier and the time of a 30-day `series/4` read as `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}
- [ ] 5.2 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate keep-machine-records-in-day-partitions-and-rollups --strict`. Verify each exits 0. {tokens: 15000}
