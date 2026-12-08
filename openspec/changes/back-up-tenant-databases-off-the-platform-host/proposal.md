## Why

The owner's rule, 2026-12-08: "Tenant backups are never kept on the prod server at all." The tenants cluster of `axonn-prod` (PostgreSQL 18, port 5433, 125 databases, 1.06 GB in total, the largest 11 MB) is backed up today by the backups role's pgBackRest stanza `tenants`, whose full and differential timers, WAL archiving, drill and WAL check all write to the prod host's own Garage (`packages/lagrange_host/priv/ansible/roles/backups`), and the databases role's pre-change dump keeps whole-cluster dumps under `/var/backups/lagrange/postgresql`. A prod disk that fills (it did on 2026-12-06) takes the backups with it.

The owner also said: "The tenant backup server will be connected later, separately. For now, back up only the users' databases to the dev server; it should not take much space." The dev server is host loop-217 (217.194.148.240, 32 GB free on `/`).

## Evidence

- `packages/lagrange_host/priv/ansible/roles/backups/defaults/main.yml` listed `tenants-full` and `tenants-diff` among the platform host's backup units before this change.
- `packages/lagrange_host/priv/ansible/roles/databases/templates/cluster.conf.j2` set `archive_command` for every cluster, the tenants cluster included.

## What Changes

- The backups role gets a timer that dumps each database of the tenants cluster with `pg_dump -Fc` and streams it into a restic repository on another host over sftp, named by the inventory variable `lagrange_tenant_backup_repo`. No dump is written to the platform host. Retention is 7 daily and 4 weekly snapshots per database. A failed dump or upload fails the unit into the journal.
- The role refuses a repository that resolves to the platform host itself.
- The tenants cluster leaves every backup that lands on the platform host: its pgBackRest stanza, full and differential timers, WAL archiving, WAL check, drill and restore, and the databases role's pre-change dump.
- A new role `tenant_backup_target` runs on the backup host (loop-217): a chrooted sftp-only account, an `ext4` image of a fixed size (default 10 GB) holding the repository, and a refusal to converge when the host lacks the space.
- The host task in `tasks.md` carries the inventory values and the exact host steps; none is applied by this change.

## Non-Goals

- The platform's own databases (`axonn_prod`, `reelsberry_prod`) and their pgBackRest, restic and dump backups stay as they are.
- The permanent tenant backup server, connected later and separately.
- Deleting the tenants data already in prod's Garage and `/var/backups`: the host task lists the commands; this change applies no host write.
- Removing a dropped database's old snapshots from the remote repository earlier than the 4 weekly generations.

## Impact

- `packages/lagrange_host/priv/ansible/roles/backups` (defaults, tasks, templates).
- `packages/lagrange_host/priv/ansible/roles/databases` (`cluster.conf.j2`, `package_dump.yml`, `lagrange-pg-dumps`).
- `packages/lagrange_host/priv/ansible/roles/tenant_backup_target` (new) and `roles/roles.exs`.
- `packages/lagrange_host/test/`.

## Consumers

- Axonn: `ops/ansible/inventory` for `axonn-prod` sets `lagrange_tenant_backup_repo`; loop-217's variables set `lagrange_tenant_backup_pubkey`. Until the repository is set the tenants cluster has no backup, and the converge says so.
  Cost: the tenants cluster restarts once, to stop archiving; a nightly dump of 125 small databases through the platform host's network.
  Escape hatch: unset `lagrange_tenant_backup_repo` to stop the dumps.
- Reelsberry and other products: their hosts name no tenants cluster, so nothing changes.
