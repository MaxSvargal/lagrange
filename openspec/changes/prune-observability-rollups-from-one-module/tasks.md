## 1. Pin what the prunes delete today

- [ ] 1.1 Write `packages/lagrange_observability/test/lagrange/observability/rollup_prune_characterization_test.exs` first, `async: false` with a `reason:` like `retention_test.exs`. Use one enrolled source and one non-source node, with a fixed `now`. Assert that `Fold.prune(now)` deletes the source's minute rollup at 15 days and keeps the one at 13 days. It keeps the non-source node's minute rollup at 15 days, deletes the hour rollup at 401 days and keeps the one at 399 days. Also assert that `Rollup.prune_cutoff/0` lies between 35 days ago measured before and after the call. Green on `main`. Verify the new test and `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/retention_test.exs test/lagrange/observability/rollup_reporter_test.exs test/lagrange/observability/fold_test.exs`. {tokens: 30000}
  Fault-injection plan: drop the `node in ^names` filter in `Fold.prune/1`; the non-source node case fails.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/rollup_prune_characterization_test.exs`.

## 2. One module

- [ ] 2.1 Add `Lagrange.Observability.Retention` by the design's target interface, and move `Fold.prune/1`'s body into `Retention.prune/1` and `prune_minutes/2`. Delete `Fold.prune/1` and its two attributes, and make `Workers.Partitions.perform/1` call `Retention.prune()`. Point the characterization test at `Retention.prune/1` with no other edit. Verify the test from 1.1 and `fold_test.exs`, `retention_test.exs` and `rollup_reporter_test.exs`. {tokens: 25000}
  Fault-injection plan: swap `source_minute_days/0` and `hour_days/0` in `prune/1`; the 15-day and 401-day cases fail.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/rollup_prune_characterization_test.exs`.
  Oracle: `git grep -n '@source_minutes_days\|@hour_days\|def prune' packages/lagrange_observability/lib/lagrange/observability/fold.ex` prints nothing.
- [ ] 2.2 Make `Rollup.prune_cutoff/0` read `Retention.rollup_days/0` through `Retention.cutoff/2` and delete `@retention_days` from `rollup.ex`. Make `Observability.prune_rollups/1` delegate to `Retention.prune_minutes(Retention.cutoff(days), :all)`, keeping its spec and doc. Verify the test from 1.1 and `rollup_reporter_test.exs` (its prune case calls `prune_rollups/1` unchanged), and that `mix gatehouse.api` reports `packages/lagrange_observability/api.snapshot` unchanged. {tokens: 20000}
  Fault-injection plan: make `cutoff/2` add `days` instead of subtracting them; the rollup reporter prune case keeps its old row and fails.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs:47`.
- [ ] 2.3 Update the moduledocs. `Fold` names folding only and points deletion to `Retention`. `Workers.Partitions` names `Retention.prune/1`. `Retention` names `observability/FR-005` and `FR-018` and the ages. Verify `mix gatehouse.step text` and `mix gatehouse.step source_rules` exit 0. {no-behavior: documentation} {tokens: 8000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix gatehouse.openspec.task_commit prune-observability-rollups-from-one-module --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
