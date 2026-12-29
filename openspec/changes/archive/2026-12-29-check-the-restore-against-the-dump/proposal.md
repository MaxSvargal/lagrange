## Why

On 2026-11-25 the restore check of `lagrange-pg-dumps.timer` on the loop host
was red on every run: the journal of `lagrange-pg-dumps.service` reads
"restore check failed for 18/main: .../20261125T021000Z-18-main.sql.gz
restores to [...] but the cluster holds [...]". The two lists held about 195
databases, almost all `resher_test_*` test databases that lanes create and
drop all day. The restore reproduced the dump; the comparison was against the
live cluster read after the restore. In the 2026-11-25 failure the restored
copy held one database (`resher_test_rstails_c_4b6626fi1`) that the live
cluster had dropped meanwhile, and every shared database had the same table
count. The 2026-11-24 dump failed the same way with a dozen databases created
or dropped since. So the daily dumps are not proven restorable, although they
restore.

`packages/lagrange_host/priv/ansible/roles/databases/files/lagrange-pg-dumps:81`
(`restore_check` begins at line 69 on the base) reads the live inventory with
`inventory as_owner -p "$port"` after the scratch restore, which on this host
takes hours. `deployment/FR-374` says "the same databases with the same count
of user tables as the running cluster" and does not say when the cluster is
read.

## What Changes

- **The check compares the restore with what the dump held.** The script reads
  the live inventory (database and user table count) once before and once
  after `pg_dumpall`. A database is expected in the restore when the dump
  connects to it (`\connect` line) and both readings agree. A database that
  appears, vanishes or changes its table count while the dump runs, or that a
  lane drops after the dump, no longer decides the verdict.
- **A real loss stays red.** An expected database missing from the restore, or
  holding fewer tables than expected, fails the run naming it and keeps the
  dump.
- The failure message names the short entries and the restored inventory.

## Non-Goals

- Changing the dump, its rotation or the timer (`deployment/FR-373`,
  `deployment/FR-374`).
- A consistent snapshot of all databases at one instant: `pg_dumpall` dumps
  each database in its own transaction, so a database that changes during the
  dump is skipped by the check, not proven.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: one requirement is added, `deployment/FR-598` (the restore
  check compares with what the dump held).

## Metric

Restore checks that fail only because a test database was created or dropped
after the dump started: 0 (was every run on 2026-11-24 and 2026-11-25).

## Impact

- `packages/lagrange_host/priv/ansible/roles/databases/files/lagrange-pg-dumps`
  and `packages/lagrange_host/test/pg_live_cluster_test.exs`.
- Needs `keep-the-live-cluster` (`deployment/FR-374`) landed, which carries both
  files; on the tree it is already present, so `depends_on` names it.
