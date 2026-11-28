## Why

Three RESHER prepushes of about 100 went red on `ERROR 40P01 (deadlock_detected)` while one test partition set up its
database, before any test ran, with every other partition green (`design.md`, `## Evidence`). Each such red costs a
full prepush (about 45 min) and, on a train, a culprit search (`coding-loop/FR-1586`), and it reads as the tree's red.
Two gaps let it through:

1. The lane runner retries a failed test alone (`packages/gatehouse/lib/gatehouse/tests/lanes.ex:262`,
   `packages/gatehouse/lib/gatehouse/tests/lanes.ex:719`), but a partition whose setup failed has no failed test, so
   there is nothing to rerun and the partition stays red.
2. Partitions of one run share one PostgreSQL server. The kit takes the role lock only while it builds a template
   (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:774`) and the template lock around the template
   (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:762`); the per partition `CREATE DATABASE`, `REVOKE
   CONNECT` and `GRANT CONNECT` of a clone run under no lock at all
   (`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:553`,
   `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex:562`). Those statements write cluster-wide catalogs
   (`pg_database`, its ACL column and `pg_authid`).

Searched first over `openspec/changes` (`40P01`, `deadlock`, `advisory`, `setup`, `retry`): the four nearest changes are
approved and none covers this. `check-a-pushed-tree-once-and-retry-a-bare-failure` retries a bare hook failure of a
push. `class-a-memory-thrash-red-as-the-harness` reads host pressure at failure time, which a deadlock does not show.
`prevent-flaky-tests-at-the-platform` (axonn schema) removes flake classes of tests and says the runner retries a
failed test alone; setup deadlocks are not one of its five classes. `retry-a-run-parked-on-a-machine-fault` retries a
parked loop run, not a partition. `testing/FR-1006` and `testing/FR-1302` only rerun failed tests. No extension fits,
so this is a new draft.

## What Changes

- **`testing/FR-1607`: a partition that fails before its first test on a transient database error is rerun once.** The
  lane runner reruns it when the log holds SQLSTATE 40P01, 40001 or 55P03, no test of the partition ran and no other
  partition failed a test. It prints the red as a harness fault with the SQLSTATE and the rerun's outcome.
- **`testing/FR-1608`: the kit's test database setup takes a server-wide advisory lock around its cluster-wide catalog
  writes.** `pg_advisory_lock` on the maintenance database covers the role upserts, `CREATE DATABASE` of a clone and the
  `REVOKE`/`GRANT CONNECT` that follow, so partitions on one server never deadlock on them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1607` and `testing/FR-1608`.

## Non-Goals

- No change to the rerun of a failed test alone (`testing/FR-1006`, `testing/FR-1302`).
- No rerun when any partition failed a test, when a test ran in the partition, or for any SQLSTATE outside the three.
- No change to RESHER code; the app side is stated in `design.md`, D3.
- The orchestrator's bridge that requeues such a red (trainq `harness_fault`, `rsdeadlock-1128`) stays until this lands.
