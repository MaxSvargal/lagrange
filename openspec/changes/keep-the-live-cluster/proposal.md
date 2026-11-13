## Why

MEASURED 2026-11-13 on the loop host: a minor bump of the PostgreSQL pin
(18.6 to 18.7) ran `pg_dropcluster --stop 18 main` from the `databases` role,
because the drop's only guard was "the package task changed and `main`
exists". The host's named cluster is `main`, so the live cluster holding the
loop databases and the staging database was dropped, and the next task
created an empty one. No backup existed. The loop's turn limit, kept only in
that database, fell back to its default. The role also has no path for a
major version change of a named cluster other than the loop's.

## What Changes

- **Keep the live cluster** (`deployment/FR-371`): drop the default cluster
  only when the install itself made it, no row names it, and it holds
  nothing; refuse with a clear message rather than drop in doubt.
- **Upgrade on a major change** (`deployment/FR-372`): an older-major
  cluster of a row's name that holds databases is upgraded with
  `pg_upgradecluster -m upgrade` and read back; the old one is kept with
  `start.conf` set to `manual`. The loop host's existing upgrade
  (`deployment/FR-249`) uses the same task file.
- **Dump before a package change** (`deployment/FR-373`): every running
  cluster is dumped whole to a dated file under a root-only directory,
  keeping three.
- **Daily checked dumps on the loop host** (`deployment/FR-374`): a
  persistent timer dumps the loop host's cluster daily, keeping seven, and
  proves each dump restores into a scratch server.
- **Turn limit on every converge** (`deployment/FR-375`): the `loop_host`
  role sets the loop's turn limit to the sum of the accounts' `turns`.

## Non-Goals

- Off-host copies of the loop host's dumps. The `backups` role keeps its
  scope (design D6).
- Changing the major version pin itself.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: ADDED `deployment/FR-371` to `deployment/FR-375`.

## Impact

App: `lagrange_host`.

- `packages/lagrange_host/priv/ansible/roles/databases/`: `packages.yml`,
  new `package_dump.yml`, `package_cluster.yml`, `cluster_upgrade.yml`,
  `upgrade.yml`, `loop_dumps.yml`, the `lagrange-pg-dumps` script and its
  service and timer templates; `cluster.yml`, `loop_upgrade.yml` and
  `main.yml` include them.
- `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/`: new
  `turns.yml`, included from `account.yml`.
- On the loop host after converge: `/var/backups/lagrange/postgresql` (root,
  `0700`), `lagrange-pg-dumps.timer`, and a turn limit read from the
  inventory.

## Consumers

- `ops/ansible` inventory of the loop host (`dev-server`), which converges
  the `databases` and `loop_host` roles today; every platform host converges
  the `databases` role.
  Cost: one script, two units and four task files in an existing role; one
  dump per package change; a nightly dump and scratch restore on the loop
  host.
  Escape hatch: `lagrange_pg_dump_keep`, `lagrange_pg_dump_daily_keep` and
  `lagrange_pg_dump_daily_schedule` in the inventory; a host without
  `lagrange_db_loop` gets no timer; an account row without `turns` leaves
  the limit to `mix lagrange.loop limits`.
- The RESHER staging database on the same cluster, which the dumps cover.
  Cost: none beyond the above.
  Escape hatch: none needed; the dump reads only.
