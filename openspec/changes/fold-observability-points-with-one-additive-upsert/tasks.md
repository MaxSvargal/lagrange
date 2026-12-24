## 1. Pin the rollups

- [ ] 1.1 Write `packages/lagrange_observability/test/lagrange/observability/fold_rollup_characterization_test.exs` first, shaped like `fold_test.exs`: two sources with one gauge metric each in minute M; for the first, batch 1 holds gauge points 0.2 and 0.6, counter points 100 and 160 and a histogram with buckets `[1, 2, 0]` in M, and batch 2, folded by a second `Fold.run/1`, holds gauge 0.4 in M, counter 20 in M+1 and histograms in M with buckets `[0, 1, 1]` and with other bounds; then `Fold.fold_late/3` adds a gauge point to M. Assert every `Rollup` row's `count`, `value`, `min`, `max`, `bounds` and `buckets` and every `HourRollup` row's `count`, `value`, `min` and `max`. Green on `main`. Verify the new test and `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/fold_test.exs test/lagrange/observability/series_test.exs`. {tokens: 30000}
  Fault-injection plan: make `merge/2` keep the incoming `count` alone; the second-run counts of M fail.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/fold_rollup_characterization_test.exs`.

## 2. Add, do not recompute

- [ ] 2.1 Write a test first in `packages/lagrange_observability/test/lagrange/observability/fold_test.exs`: after a fold of 3 points into hour H, delete H's minute rows (as the 14-day prune does) and `fold_late/3` one more point into H; the hour row counts 4. It is red on `main` (the hour is recomputed from the one minute left and counts 1). Then make `HourRollup`'s `:record` an additive upsert on `per_hour` (`atomic_update` with `atomic_ref` for `count` and `value`, `LEAST`/`GREATEST` fragments for `min` and `max`), and make `Fold` sum the minute rows it folds into hour rows and write them with one `Ash.bulk_create`, deleting `write_hour/4`. Verify the new case, the test from 1.1 unchanged, `series_test.exs` and `retention_test.exs`. {tokens: 35000}
  Fault-injection plan: keep `upsert_fields` replacing `count` in `HourRollup`'s `:record`; the late-batch case counts 1 and the second run of 1.1 fails.
  Caught-by: the new late-hour case in `packages/lagrange_observability/test/lagrange/observability/fold_test.exs`.
- [ ] 2.2 Write a test first in the same file: a `Fold.run/1` over 3 batches touching 4 minute rows and 2 hours, counted on the repo's query telemetry event, sends no `SELECT` on `observability_rollups` and one `INSERT` into it. It is red on `main` (one read and one upsert per minute row). Then add `Rollup`'s `:fold` action as the proposal names it, and make `Fold` write each page's minute rows through it with one `Ash.bulk_create`, deleting `write/5` and `merge/2`. Verify the new case, the test from 1.1 unchanged, `fold_test.exs` and `rollup_reporter_test.exs`. {tokens: 35000}
  Fault-injection plan: drop the `buckets` `atomic_update` from `:fold`; the histogram rows of 1.1 hold only the second batch's buckets.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/fold_rollup_characterization_test.exs`.

## 3. One fold at a time

- [ ] 3.1 Write `packages/lagrange_observability/test/lagrange/observability/fold_lock_test.exs` first, `async: false` with a `reason:`, with connections checked out `sandbox: false` as `packages/lagrange_kernel/test/lagrange/tenancy/fair_engine_locking_test.exs` does: while another connection holds the fold's advisory lock in an open transaction, `Fold.run/1` answers 0 within a second and leaves every batch unfolded; after that transaction ends, it folds them. It is red on `main` (the run folds). Then take `pg_try_advisory_xact_lock` with the fold's key first in `run/1`'s transaction and fold nothing without it. Verify the new test, the test from 1.1 and `fold_test.exs`. {tokens: 30000}
  Fault-injection plan: take `pg_advisory_xact_lock` (waiting) instead; the run waits past a second and the test fails.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/fold_lock_test.exs`.
- [ ] 3.2 Update `Fold`'s moduledoc to name the additive upsert and the one-run lock in a sentence each. Verify `mix gatehouse.step text` and `mix gatehouse.step source_rules` exit 0. {no-behavior: documentation} {tokens: 5000} {tier: standard}

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.task_commit fold-observability-points-with-one-additive-upsert --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
