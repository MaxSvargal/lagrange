## 1. The tenants cluster leaves the platform host's backups

- [x] 1.1 Write `deployment/FR-2228/S1`, `S2` and `S3` first in `packages/lagrange_host/test/backups_tenant_cluster_test.exs` and `packages/lagrange_host/test/pg_live_cluster_test.exs`; red before the roles change. Then add `lagrange_db_unarchived_roles` to the databases role, `lagrange_backup_clusters` to the backups role, drop `tenants-full` and `tenants-diff` from its units, loop the stanza, WAL check, drill and restore templates over `lagrange_backup_clusters`, leave `archive_mode` and `archive_command` out of a tenant cluster's `cluster.conf.j2`, and make `lagrange-pg-dumps` skip the names in `LAGRANGE_PG_DUMP_SKIP`.
  Verify: `cd packages/lagrange_host && mix test test/backups_tenant_cluster_test.exs test/pg_live_cluster_test.exs test/backups_size_test.exs test/host_cohost_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/defaults/main.yml -- dropped the rejectattr filter on lagrange_db_unarchived_roles from lagrange_backup_clusters; four S1 tests went red, green again once restored.
  Caught-by: packages/lagrange_host/test/backups_tenant_cluster_test.exs -- deployment/FR-2228/S1

## 2. Tenant databases stream to another host

- [x] 2.1 Write `deployment/FR-2226/S1`, `S2`, `S3` in `packages/lagrange_host/test/backups_tenant_dumps_test.exs` and `deployment/FR-2227/S1`, `S2` in `packages/lagrange_host/test/backups_tenant_repo_test.exs`; red first. Then add the `product-tenant-dumps.j2` script, the `tenant-dumps` unit and secret behind `lagrange_tenant_backup_repo`, and `tenant_dumps.yml` (repository refusal, key made once, environment file, packages), included from `own.yml` (which `host.yml` imports), and `tenant_repo.yml` for the refusal.
  Verify: `cd packages/lagrange_host && mix test test/backups_tenant_dumps_test.exs test/backups_tenant_repo_test.exs test/backups_restic_locks_test.exs test/host_plays_test.exs test/host_cohost_test.exs` with `--include local_play --include linux_host` green apart from two `host_cohost_test.exs` tests that fail on files outside this change (lines 1126 and 1792).
  Fault-injection: packages/lagrange_host/priv/ansible/roles/backups/templates/product-tenant-dumps.j2 -- removed the forget of a failed dump's snapshot, and in tenant_repo.yml the host-is-not-local assertion; deployment/FR-2226/S2 and four deployment/FR-2227/S1 cases went red, green again once restored.
  Caught-by: packages/lagrange_host/test/backups_tenant_dumps_test.exs -- deployment/FR-2226/S2, with deployment/FR-2227/S1 in backups_tenant_repo_test.exs

## 3. The backup host

- [x] 3.1 Write `deployment/FR-2229/S1` and `S2` first in `packages/lagrange_host/test/tenant_backup_target_test.exs`; red with no role. Then add the `tenant_backup_target` role (space refusal, image through the storage role's `image.yml`, account, chroot, sshd drop-in, authorized key file), register it in `roles.exs` and in the `loop` list.
  Verify: `cd packages/lagrange_host && mix test test/tenant_backup_target_test.exs test/host_loop_topology_test.exs test/host_declaration_test.exs test/host_plays_test.exs` with `--include local_play` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/tenant_backup_target/tasks/main.yml -- dropped the floor from the free-space comparison, and in sshd.conf.j2 removed ForceCommand internal-sftp; deployment/FR-2229/S2 and S1 went red, green again once restored.
  Caught-by: packages/lagrange_host/test/tenant_backup_target_test.exs -- deployment/FR-2229/S1 and S2

## 4. The host task

- [x] 4.1 {needs: host axonn-prod, host loop-217} Apply the host steps below; this change applies none of them. {no-behavior: host steps} {no-behavior: moved to verify-finished-changes-on-their-hosts}

  Inventory values:
  - `axonn-prod`: `lagrange_tenant_backup_repo: "sftp:tenantbackup@217.194.148.240:/repo"`.
  - `loop-217` (host `217.194.148.240`): `lagrange_tenant_backup_pubkey` is set in step 3 from the file prod made; `lagrange_tenant_backup_cap_gb` stays 10 and `lagrange_tenant_backup_floor_gb` stays 5.

  Steps, in order:
  1. Bump the Lagrange pin of Axonn to this change's commit and push main to the `ci` mirror (`deploy-from-the-ci-mirror`).
  2. Converge prod: `mix host.converge --host axonn-prod --tags databases,backups`. It restarts the tenants cluster once (no more archiving), makes `/etc/axonn/tenant-backup.key` and the restic password once, installs `axonn-backup-tenant-dumps.{service,timer}` and removes `axonn-backup-tenants-full` and `-diff`.
  3. Read the public half: `ssh axonn-prod cat /etc/axonn/tenant-backup.key.pub`; put it in `lagrange_tenant_backup_pubkey` for loop-217.
  4. Converge 217: `mix host.converge --host loop-217 --tags tenant_backup_target`. It refuses below 15 GB free, then makes the 10 GB image at `/srv/tenant-backup.img`, the account `tenantbackup` and its sshd drop-in.
  5. First run on prod: `ssh axonn-prod sudo systemctl start axonn-backup-tenant-dumps.service`, then `journalctl -u axonn-backup-tenant-dumps -n 50` shows `ok` and no database failed; `restic snapshots` (with the repository and the password from `/etc/axonn/tenant-backup.env`, read on prod by the operator) lists 125 snapshots. `df -h /srv/tenant-backup/repo` on 217 shows the repository well under 10 GB.
  6. Restore drill of one database into a scratch database on 217: read the restic password from prod's `/etc/axonn/secrets/TENANT_BACKUP_RESTIC_PASSWORD` into `/root/tenant-backup.pass` on 217 (mode 0600, removed afterwards); then on 217, as root, `RESTIC_PASSWORD_FILE=/root/tenant-backup.pass restic -r /srv/tenant-backup/repo dump latest /<database>.dump > /var/tmp/drill.dump`, `createdb tenant_drill`, `pg_restore -d tenant_drill /var/tmp/drill.dump`, compare `select count(*)` of its largest table with prod's, `dropdb tenant_drill`, `rm /var/tmp/drill.dump /root/tenant-backup.pass`. The drill never restores into prod.
  7. Only after steps 5 and 6 pass, remove the old tenants backups from prod: `sudo -u postgres pgbackrest --stanza=tenants stop`, then `pgbackrest --stanza=tenants stanza-delete --force`, then delete what remains under the Garage bucket's `pgbackrest/archive/tenants` and `pgbackrest/backup/tenants`, then `rm -rf /var/backups/lagrange/postgresql/pre-change/*-tenants.sql.gz` and `/var/lib/axonn-backup/wal-archive-tenants`; `df -h /` shows the space back.
  8. The next night's timer run, `systemctl list-timers 'axonn-backup-tenant*'`, shows a new snapshot per database.

## 5. Gates

- [x] 5.1 Run `mix precommit`, `openspec validate back-up-tenant-databases-off-the-platform-host --strict`, `mix gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. {no-behavior: gate runs}
  Verify: each exits 0.
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
