## 1. Pin the flush

- [ ] 1.1 Write a test first in `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`, on a reporter started with `funnels?: true`: three metrics recorded in minute M, funnel events of two tenants for one step in M and one more in M+1 flush together to three node rows and two `*` rows counting 2 and 1, with their `count`, `value`, `bounds` and `buckets`; a second flush writes nothing more. Green on `main`. Verify `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/rollup_reporter_test.exs`. {tokens: 25000}
  Fault-injection plan: count each funnel event as its own row; the `*` row for M counts 1.
  Caught-by: the new flush case in `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`.

## 2. A failed flush loses nothing

- [ ] 2.1 Write a test first in the same file: a metric and a funnel event in minute M; `flush/2` called from a process with no sandbox access raises; `flush/2` then called from the test process writes M's node row and its `*` row. It is red on `main` (the entries were taken and the cursor moved, so the second flush writes 0 rows). Then select the entries in `take_before/2` and delete them with `:ets.select_delete/2` after the write, keep `funnels_since` in the reporter's table and set it after the write, and write `:persistent_term` only in `init/1`. Verify the new case, the case from 1.1 and the file. {tokens: 30000}
  Fault-injection plan: set `funnels_since` before the funnel read again; the second flush has no `*` row.
  Caught-by: the new failed-flush case in `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`.

## 3. One statement per flush

- [ ] 3.1 Write a test first in the same file: a flush of three node rows and two funnel rows, counted on the repo's query telemetry event, sends one `INSERT` into `observability_rollups` and one `SELECT` on `observability_funnel_events` holding `GROUP BY`. It is red on `main` (five inserts, and the events read whole). Then write the rows with one `Ash.bulk_create` on `Rollup`'s `:record` (`return_errors?: true`, each error counted and logged as `write/1` does), and count the funnel events with one grouped `Ecto.Query` through `Lagrange.Resource.repo()`. Verify the new case, the cases from 1.1 and 2.1 unchanged, and the observability suite. {tokens: 30000}
  Fault-injection plan: group the funnel query by funnel and step only; the case from 1.1 writes one `*` row counting 3.
  Caught-by: the flush case from 1.1 in `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`.

## 4. Gates

- [ ] 4.1 Run `mix gatehouse.openspec.task_commit write-a-rollup-flush-in-one-statement --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
