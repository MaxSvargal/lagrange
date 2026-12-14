## Why

The owner, 2026-12-13 (lane `lgseatdb-1213`, hotfix under owner grant 20):
"RED on 178, every RESHER lane test run is void." A files gate
`lagrange-lane-run resher files:test/resher/actor_test.exs` logged, mid-run,
`FATAL 57P01 admin_shutdown` and then `FATAL 3D000 database
"lagrange_test_2745242_45da2457_resher" does not exist`, and ended
`files: 0 tests, 0 failures in 1 directories, exit 0`.

Two gaps, neither named by a spec:

- `testing/FR-020` says a database whose run is gone is dropped by a later
  run, and says nothing of how "gone" is read. The test kit reads it as
  `kill -0 PID` in the reaping run's own view
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:1083`, before
  this change), and drops `WITH (FORCE)`, which terminates the live run's
  backends (57P01) and removes its database (3D000). A run in a seat of
  another account or PID namespace reads as gone to every other run on the
  shared server.
- `deployment/FR-1623` says the files gate exits with the last non-zero
  status of its runs, else 0
  (`packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate:2561`,
  before this change): a run cut off before its summary, or one that ran no
  test, is a green.

## What Changes

- **`testing/FR-9175`: a run holds a lock on its run key from before its `CREATE DATABASE`; a reaper drops a database whose pid reads as gone only when it takes that lock and no backend is connected.**
- **`deployment/FR-9182`: a files gate exits 1 when a directory printed no test summary or no test ran but excluded ones.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: testing/FR-9175 (added).
- `deployment`: deployment/FR-9182 (added).

## Non-Goals

- Reading a pid's liveness across namespaces: the lock and `pg_stat_activity` decide, the pid is only a first filter.
- The pooled servers of `LAGRANGE_TEST_FRESH_SERVER=1`: a pooled server is cleared under the pool lock its run holds.

## Metric

- Run databases of live runs dropped by another run: one per RESHER run on 178 on 2026-12-13; target 0.
- Files gates ending `exit 0` with no summary or no test: target 0.

## Impact

- `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`: the run lock and `drop_dead_runs/3`.
- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`: the files gate's filter decides its exit.
- `packages/lagrange_test_kit/test/lagrange_test_kit/database_reap_test.exs`, `packages/lagrange_host/test/loop_host_lane_gate_files_test.exs`: the tests.
