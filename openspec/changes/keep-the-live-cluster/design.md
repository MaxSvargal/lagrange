## Context

The `databases` role installs the pinned PostgreSQL packages and then
dropped the default cluster `main` whenever the package task reported a
change and `main` existed. That guard assumed `main` could only be the empty
cluster a fresh install creates. On the loop host the named cluster is
`main`, and MEASURED 2026-11-13 a minor bump (18.6 to 18.7) dropped it with
the loop databases and the staging database in it; "The cluster exists" then
created an empty `main`. No dump existed to restore from. The turn limit,
kept only in the loop database as the `turns` setting, fell back to the
default and was set back by hand.

## Decisions

### D1. The drop needs proof the install made the cluster

A `stat` of `<etc>/<major>/main/postgresql.conf` runs before the install
task. The drop is considered only when the install changed, `main` exists
after it, and did not exist before. A `main` that was there before is kept
with a notice, whatever it holds: a package upgrade never creates it.

### D2. A named main is never dropped

When a row of `lagrange_db_clusters` is named `main`, the role owns that
cluster and "The cluster exists" configures it; dropping it would at best
recreate it empty. So the name guard stands on its own, independent of D1.

### D3. Refuse in doubt

A `main` that passes D1 and D2 is still read before it is dropped: the
numeric entries of `base/` (the three template databases are 1, 4 and 5)
and of `pg_tblspc/`. More than three, any tablespace, or an unreadable data
directory fails the play with the cluster's name and what it holds. Failing
leaves the host as it was; a drop cannot be undone. Data written into the
`postgres` database itself is not counted; the role never writes there.

### D4. A major change upgrades in place of a create

`cluster_upgrade.yml` runs before "The cluster exists" for each row. It
finds the newest older major of the row's name. When that cluster holds
databases (D3's count) and the pinned major has no cluster of the name, or
an empty one, it upgrades with `pg_upgradecluster -v <pin> -m upgrade`. An
empty pinned-major cluster is dropped first, because `pg_upgradecluster`
cannot target an existing cluster and D2 no longer lets the package step
drop a named `main`. When both hold databases nothing moves; on the loop
port that is a failure naming the cluster, elsewhere the newer one is
served. The loop host's earlier upgrade (`deployment/FR-249`) now calls the
same `upgrade.yml`, so both paths share the room check, the read-back and
the kept old cluster.

### D5. The read-back compares database directories

After the upgrade, every numeric `base/` entry of the old cluster must be in
the new one. `pg_upgrade` keeps database OIDs from PostgreSQL 15 on, so
directory names are a cheap check that needs no running server. An older
source major would need a catalog query instead; the hosts run 17 and 18.
The old cluster stays on disk with `start.conf` set to `manual`, and the
failure message gives the two commands that serve from it again.

### D6. Dumps come from one script in the `databases` role, not from `backups`

Recommendation: do not apply the `backups` role to the loop host. It is
built for the platform's own hosts: pgBackRest stanzas per platform and
tenant cluster, a local Garage bucket, restic to an offsite store, a TLS
front and secrets, with a rehearsal that expects all of them. A loop host
has none of those pieces, and adding them for one cluster would make a
converge of the loop host depend on object storage it does not run.

Instead, one script, `lagrange-pg-dumps DIR KIND KEEP [--check]`, is
installed by the `databases` role on every host. It dumps each running
cluster with `pg_dumpall` through `gzip`, writes a `.part` file and moves it
into place only after `gzip -t`, keeps the newest `KEEP` per cluster and
kind, and creates its directories `0700` under `umask 077`. A cluster that
is down is named and skipped; its data stays on disk. Two kinds use it:

- `pre-change` (`deployment/FR-373`): run from `package_dump.yml` before the
  apt task whenever an installed version differs from the pin or a package
  is missing; keeps 3; no restore check, so a converge stays fast. A failed
  dump fails the play before any package moves.
- `daily` (`deployment/FR-374`): run by `lagrange-pg-dumps.timer`
  (`Persistent=true`, so a missed night runs at boot) on a host with
  `lagrange_db_loop`; keeps 7, which is the seven days the owner asked for.

Off-host copies stay out of scope; when the loop host gets an offsite store,
the daily directory is what to ship.

### D7. The daily dump proves it restores

With `--check`, each new dump is restored into a scratch server
(`initdb` under a `mktemp` directory, `pg_ctl` on port 5499 with no TCP
listener and a socket in the scratch directory). The script then compares,
for the live cluster and the scratch one, each database name with its count
of user tables. A difference fails the unit naming both lists and keeps the
dump. The failed unit shows in `systemctl --failed`.
The scratch directory is removed on every exit.

### D8. The turn limit comes from the inventory on every converge

`turns.yml` runs at the end of the owner's `account.yml`, after the
checkouts' setup has migrated the loop database. It sums `turns` over the
rows of `lagrange_loop_claude_accounts` that define it, reads
`mix lagrange.loop limits` as the owner in the first checkout, and calls
`limits --turns N` only when the value differs, so a second converge
reports no change. With no row defining `turns` the task is skipped and the
limit stays the operator's. A database it cannot reach gives a warning and
the converge goes on, as a failed setup does (`loop_host` design D7).

## Alternatives not taken

- Setting `create_main_cluster = false` in `/etc/postgresql-common/createcluster.conf`
  so the package never creates `main`. It would remove the drop, but it also
  changes what a fresh host gets and does nothing for a host that already
  lost its cluster; the guards in D1 to D3 are local to the role's task.
- Keeping dumps only before package changes. A database can be lost in
  other ways, and the incident showed no dump was there to restore.

## Risks

- A dump is as large as the cluster. The loop host's cluster is small;
  `KEEP` bounds the count, and the upgrade's room check stays separate.
- The pre-change dump runs while the loop writes. `pg_dumpall` is
  consistent per database, not across databases; the loop and staging
  databases do not reference each other.

## Measurements

MEASURED 2026-11-13 on the loop host: the incident above, from the
coordinator's report; recorded in `docs/agents/measurements.md`.
