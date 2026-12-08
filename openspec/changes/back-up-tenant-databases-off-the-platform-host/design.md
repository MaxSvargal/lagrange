# Design

## Evidence

- Owner, 2026-12-08: "Tenant backups are never kept on the prod server at all." and "The tenant backup server will be connected later, separately. For now, back up only the users' databases to the dev server; it should not take much space."
- Today's tenants backup, read from the roles: `lagrange_backup_units` holds `tenants-full` and `tenants-diff` (`pgbackrest --stanza=tenants`), `pgbackrest.conf.j2` and `pgbackrest.yml` loop `lagrange_db_clusters` for stanzas, `cluster.conf.j2` sets `archive_command` for every cluster when backups are on, and `package_dump.yml` dumps every running cluster whole into `/var/backups/lagrange/postgresql/pre-change`. All of it lands on the platform host.
- The cluster: PostgreSQL 18 on port 5433, 125 databases, 1.06 GB, largest 11 MB (owner's figures, 2026-12-08). A custom-format dump compresses well below that, and 7 daily plus 4 weekly generations deduplicate in restic, so the repository stays far under the 10 GB cap.
- Loop-217 has 32 GB free on `/`.

## Decisions

- **D1 A dump is streamed, never staged.** `pg_dump -Fc` writes to a pipe that `restic backup --stdin` reads. Restic 0.16 (the Ubuntu package) stores a snapshot when its input ends early, so the script runs with `pipefail` and forgets the snapshot id restic printed when the pipeline failed. A snapshot that exists therefore holds a complete dump.
- **D2 One restic repository for every database, one file path per database.** Each stream is stored as `/<database>.dump` with tag `cluster:<name>`, so `forget --keep-daily 7 --keep-weekly 4` groups by that path and keeps the generations per database. Restoring one database is `restic dump latest /<database>.dump | pg_restore`.
- **D3 The repository is an inventory value.** `lagrange_tenant_backup_repo` is `sftp:<account>@<host>:/repo`. A repository on the platform host is refused (`deployment/FR-2227`), so a later mistake cannot move the backups back onto the disk the owner ruled out. The refusal compares the repository's host with the inventory name, `ansible_host`, loopback and every address the host holds.
- **D4 The tenants cluster is selected by role.** `lagrange_db_unarchived_roles` (`tenant`, `tenants`) in the databases role names the roles that leave the host's backups; the backups role's `lagrange_backup_clusters` is the cluster list without them. The scripts and `pgbackrest.conf` loop that list. `tenants-full`, `tenants-diff` leave `lagrange_backup_units`.
- **D5 The pre-change dump skips the tenants cluster.** The owner's rule covers "any backup" on the platform host, and the pre-change dump keeps three whole-cluster copies there. A PostgreSQL package change therefore leaves the tenants cluster without a pre-change dump; its nightly streamed dump is the safety net. `lagrange-pg-dumps` reads `LAGRANGE_PG_DUMP_SKIP`, a list of cluster names, set by `package_dump.yml`.
- **D6 The size cap is a filesystem image.** The backup host's repository lives on an `ext4` image of the cap's size, made with the storage role's `image.yml` (the one the loop volume uses), so a writer cannot pass the cap and a full repository fails the nightly unit, not the host. A check that refuses at the cap would have to run beside the repository and could not stop an upload in flight.
- **D7 The account is chrooted and sftp-only.** A drop-in in `/etc/ssh/sshd_config.d` matches the account: `ForceCommand internal-sftp`, a root-owned `ChrootDirectory` holding the mounted repository, no TTY, no forwarding, and `AuthorizedKeysFile` pointing at a root-owned file with the one key. The platform host makes the key pair once, as the host backup role does, and the key's public half is an inventory value on the backup host.

## Risks / Trade-offs

- Until the repository exists and the first dump runs, the tenants cluster has no backup. The previous backup stays in prod's Garage until the host task removes it, so the host task removes it only after the first dump and the drill pass.
- A PostgreSQL package change has no pre-change dump of the tenants cluster (D5).
- A database dropped from the cluster keeps its last snapshots in the repository until the pruning policy drops them by count only; the cap bounds the damage.
- An sftp pipe that stalls holds the unit; the unit's `TimeoutStartSec` ends it and the journal records the failure.

## Forward review

### Related changes

`keep-a-platform-hosts-backups-to-what-changed` (`deployment/FR-2218`) shrinks the platform stanza and is untouched. `bound-check-and-build-disk-on-product-hosts` is the sibling hotfix for disk quotas on product hosts and edits other roles.

### Options

Two-way door: unset `lagrange_tenant_backup_repo` to stop dumps; the stanza removal is the one step that is not reverted by a converge, because the tenants stanza data stays in Garage until the host task deletes it. The alternatives rejected: a staging directory on the platform host (the owner's rule), a pgBackRest repository on the backup host (the cluster's whole size and WAL stream, not "the users' databases", and a second repository type to run).

### Load and time budget

125 dumps of at most 11 MB, one at a time, at 01:45 UTC; a few minutes of one core and about 1 GB read once. The unit runs in the backup slice, memory-bounded.

### Complexity

O(databases) dumps per night; one `forget --prune` over the repository per run.

### Resource bounds

The platform host holds no dump. The backup host holds at most the cap (10 GB default) on an image; the platform host's slice bounds memory.

### Recursion and re-entry

The unit is a oneshot; a second start while one runs waits on the repository lock, which restic takes per snapshot.

### Failure and degraded mode

Backup host down: the unit fails, the journal line `signal=tenant-dumps state=fail` is written and the next night retries. Repository full: restic fails the upload, the partial snapshot is forgotten, the unit fails.

### Security and tenancy

The account on the backup host can only read and write the repository, inside a chroot, with one key. Dumps are encrypted by restic with a password the platform host generates once and keeps in its secrets directory. Tenant data leaves the platform host only encrypted.

### Public interface

New inventory values: `lagrange_tenant_backup_repo`, `lagrange_tenant_backup_pubkey`, `lagrange_tenant_backup_cap_gb`, `lagrange_tenant_backup_floor_gb`.

### Observability

Journal lines `signal=tenant-dumps state=ok|fail detail=...` through the backups role's signal unit, and the unit's own logs.

### Second and third step

The permanent tenant backup server replaces the repository value and the target role's host; nothing else changes.
