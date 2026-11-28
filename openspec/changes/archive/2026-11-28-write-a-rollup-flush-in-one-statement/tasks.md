## 1. Pin the flush

- [x] 1.1 Write a test first in `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`, on a reporter started with `funnels?: true`: three metrics recorded in minute M, funnel events of two tenants for one step in M and one more in M+1 flush together to three node rows and two `*` rows counting 2 and 1, with their `count`, `value`, `bounds` and `buckets`; a second flush writes nothing more. Green on `main`. Verify `cd packages/lagrange_observability && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/observability/rollup_reporter_test.exs`. {tokens: 25000}
  {no-behavior: characterisation test, green on the old code too; it pins the flush output the later tasks must keep}
  Caught-by: the later injections that merge the funnel minutes (3.1) turn this case red: `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`, "a flush writes the node rows and the funnel counts of every finished minute once".
  Verify: rollup_reporter_test.exs 5 passed; observability suite 84 of 85, the one failure is RunsTest (stale window, base).

## 2. A failed flush loses nothing

- [x] 2.1 Write a test first in the same file: a metric and a funnel event in minute M; `flush/2` called from a process with no sandbox access raises; `flush/2` then called from the test process writes M's node row and its `*` row. It is red on `main` (the entries were taken and the cursor moved, so the second flush writes 0 rows). Then select the entries in `take_before/2` and delete them with `:ets.select_delete/2` after the write, keep `funnels_since` in the reporter's table and set it after the write, and write `:persistent_term` only in `init/1`. Verify the new case, the case from 1.1 and the file. {tokens: 30000}
  Fault-injection: (a) set `funnels_since` before the funnel read: the failed-flush case failed, the second flush wrote 3 rows, not 5; (b) deleted the entries before the funnel read: it failed, 2 rows, not 5. Also red on the old code.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`, "a flush that raises keeps the minute and the funnel cursor for the next one".
  Verify: rollup_reporter_test.exs 5 passed; observability suite 84 of 85, the one failure is RunsTest (stale window, base).

## 3. One statement per flush

- [x] 3.1 Write a test first in the same file: a flush of three node rows and two funnel rows, counted on the repo's query telemetry event, sends one `INSERT` into `observability_rollups` and one `SELECT` on `observability_funnel_events` holding `GROUP BY`. It is red on `main` (five inserts, and the events read whole). Then write the rows with one `Ash.bulk_create` on `Rollup`'s `:record` (`return_errors?: true`, each error counted and logged as `write/1` does), and count the funnel events with one grouped `Ecto.Query` through `Lagrange.Resource.repo()`. Verify the new case, the cases from 1.1 and 2.1 unchanged, and the observability suite. {tokens: 30000}
  Fault-injection: (a) wrote the rows with `batch_size: 1`: the one-statement case failed, 5 inserts, not 1; (b) grouped the funnel query by funnel and step only: the one-statement case, the failed-flush case and the case from 1.1 all failed, 4 rows, not 5. Also red on the old code.
  Caught-by: `packages/lagrange_observability/test/lagrange/observability/rollup_reporter_test.exs`, "a flush sends one insert and one grouped select" and "a flush writes the node rows and the funnel counts of every finished minute once".
  Verify: rollup_reporter_test.exs 5 passed; observability suite 84 of 85, the one failure is RunsTest (stale window, base).

## 4. Gates

- [x] 4.1 Run `mix gatehouse.openspec.task_commit write-a-rollup-flush-in-one-statement --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
