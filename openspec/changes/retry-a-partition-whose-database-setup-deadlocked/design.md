## Context

RESHER runs its tests in partitions (`test-5of8` and the like); each partition runs the `test` alias of
`mix.exs` (`resher.test.db --preflight`, `resher.db.roles`, `ash.setup --quiet`, `ecto.migrate` of the test
migrations, then `test`, RESHER mix.exs line 227) against one PostgreSQL test server. The lane runner reruns a failed test alone;
a red setup has no test to rerun.

## Evidence

What I read, read-only: RESHER `origin/main` mix.exs (line 227), `tools/mix/tasks/resher.db.roles.ex`,
`tools/mix/tasks/resher.test.db.ex`, `tools/db/roles.ex`, `test/test_helper.exs`, `priv/repo/migrations` (extension
lines); Lagrange `packages/gatehouse/lib/gatehouse/tests/lanes.ex` and
`packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`. What I did not run: any RESHER mix task, any test, any
reproduction of the deadlock; I did not read the three logs (below).

1. The three reds, as the lane's brief states them: `/home/dev2/orch/prepush-rstrain42-1127.log` ("Setup failed ...
   AshPostgres.DataLayer: ERROR 40P01"), `/home/dev2/orch/prepush-rstrain83-1128.log` and
   `/home/dev2/orch/hotfix-rsperson-1128.prepush.log` (`test-5of8`, RESHER test/test_helper.exs line 126). The files are not
   readable from dev1 (`Permission denied` on `ls` and on grep), so no line of them is quoted here; the lines above are
   the brief's text. A later run by an account that can read them SHALL replace this item with the log lines, each cut
   to 300 characters.
2. Statements of RESHER's setup that touch a cluster-wide catalog:
   - RESHER tools/db/roles.ex line 96 `CREATE ROLE` (`pg_authid`), RESHER tools/db/roles.ex line 68 `GRANT CONNECT ON DATABASE` and
     RESHER tools/db/roles.ex line 72 `ALTER DEFAULT PRIVILEGES`, run under `pg_advisory_lock` on the `postgres` database
     (RESHER tools/db/roles.ex line 32); the comment there names `tuple concurrently updated` as the failure it prevents.
   - `ensure_database` (called from `ensure!/0`, RESHER tools/db/roles.ex line 37) and the `ecto.create` inside `ash.setup` create the database
     (`pg_database`); `ash.setup` also runs migrations whose `CREATE EXTENSION IF NOT EXISTS citext`
     (RESHER priv/repo/migrations/20261111120000_baseline.exs line 16), `pg_trgm` and `btree_gin`
     (RESHER priv/repo/migrations/20261114200711_catalog_search_extensions_extensions_1.exs line 11) write `pg_extension` and
     `pg_depend` of one database. The session lock of `resher.db.roles` is released when that task stops its
     connection (RESHER tools/db/roles.ex line 44), before `ash.setup` starts, so the `CREATE DATABASE` and the extension
     statements of other partitions run unlocked. I read no statement that I can prove is the deadlocking one: this is
     the reading of the code, not a measurement.
3. The kit, `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`: the role lock `@role_lock`
   (line 33) is taken only in `build_template/3` (line 774) and the template lock in `ensure_template/3` (line 762).
   `clone/5` runs `CREATE DATABASE ... TEMPLATE ... STRATEGY FILE_COPY` (line 553), `REVOKE CONNECT` and `GRANT CONNECT`
   (lines 559 and 562) with no lock, on a server shared by every partition of a machine.

## Goals / Non-Goals

Goals: a transient database error in setup never reads as the tree's red; setup of partitions on one server is
serialized where it writes cluster-wide catalogs. Non-goals: the rerun of tests, the server's tuning.

## Decisions

### D1. Rerun only a partition that never ran a test (`testing/FR-1607`)

A setup error leaves no test to blame, so the rule is the log's SQLSTATE plus the absence of any test line and of any
failed test in the run. One rerun, as the rerun of a test alone is bounded. Rejected: rerunning any red partition,
which hides real failures.

### D2. One fixed key on the maintenance database (`testing/FR-1608`)

The lock key is fixed and the lock is a session lock on a connection to the maintenance database, so every partition on
the server meets it whatever its database name. The existing `@role_lock` is reused as the key. Rejected: a lock per
database, which two clones of one template would not share.

### D3. The RESHER side

RESHER's own `ResherDb.Roles.ensure!/0` does not use the kit's database module, so FR-1608 does not reach its
`ash.setup`. Whether RESHER adopts the kit lock or extends its own lock over `ash.setup` is a RESHER change; this
draft's FR-1607 is the platform net for it either way.

## Risks / Trade-offs

- A rerun after a real setup failure that carries 55P03 costs one more setup; the cap is one rerun.
- The lock serializes setups, adding the length of a `CREATE DATABASE` (a file copy) per partition; measured in task 3.1.
