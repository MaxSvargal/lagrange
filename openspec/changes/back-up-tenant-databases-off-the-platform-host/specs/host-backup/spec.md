## ADDED Requirements

### Requirement: `deployment/FR-2226` - a tenant database is dumped into a restic repository on another host and never kept on the platform host

With `lagrange_tenant_backup_repo` set and a cluster of role `tenant`, the backups role SHALL install a service and a timer that dump each database of that cluster with `pg_dump -Fc` and stream the dump into the restic repository over sftp, with no file written on the platform host. The service SHALL keep 7 daily and 4 weekly snapshots, SHALL forget a snapshot whose dump failed, SHALL dump every other database after a failure, and SHALL exit non-zero naming the databases that failed, so the unit fails into the journal. With the variable unset, the role SHALL install neither and the converge SHALL say the tenant databases have no backup.

#### Scenario: each database streams into the repository {#deployment/FR-2226/S1}
- **GIVEN** a tenant cluster of two databases and a repository on another host
- **WHEN** the service runs
- **THEN** each database is dumped with `pg_dump -Fc` to standard output and stored with `restic backup --stdin`, no `-f` or `--file` option is given and no file appears under the state directory, and `restic forget --keep-daily 7 --keep-weekly 4 --prune` runs once

#### Scenario: a failed dump leaves no snapshot and fails the unit {#deployment/FR-2226/S2}
- **GIVEN** a tenant cluster of three databases, one of whose dump fails after restic has begun storing it
- **WHEN** the service runs
- **THEN** that snapshot is forgotten, the other two are stored, the service exits non-zero, and its detail names the failed database

#### Scenario: the unit follows the setting {#deployment/FR-2226/S3}
- **WHEN** the role's units are rendered with the repository set, and with it unset
- **THEN** the first holds `tenant-dumps` beside the platform's units and the second holds no `tenant-dumps` unit and no tenant dump script

### Requirement: `deployment/FR-2227` - the tenant repository is never on the platform host

The backups role SHALL refuse a converge whose `lagrange_tenant_backup_repo` is not an `sftp:` repository or names this host: its inventory name, `ansible_host`, loopback, or any address it holds. The refusal SHALL name the variable and change no file.

#### Scenario: a repository on the platform host {#deployment/FR-2227/S1}
- **WHEN** the repository is a local path, a loopback address, or the platform host's own name or address
- **THEN** the task fails naming `lagrange_tenant_backup_repo`

#### Scenario: a repository on another host {#deployment/FR-2227/S2}
- **WHEN** the repository is `sftp:` on a host that is not the platform host's
- **THEN** the task passes

### Requirement: `deployment/FR-2228` - the tenants cluster is in no backup on the platform host

The backups role SHALL give a cluster of role `tenant` no pgBackRest stanza, no full or differential timer, no WAL check, no drill and no restore entry. The databases role SHALL give such a cluster no `archive_mode` or `archive_command`, and its pre-change dump SHALL skip it. The platform cluster's backups SHALL be unchanged.

#### Scenario: the units and stanzas {#deployment/FR-2228/S1}
- **GIVEN** a host with a platform cluster and a tenant cluster
- **WHEN** the backups role renders its units, `pgbackrest.conf`, the WAL check, the drill and the restore script
- **THEN** none names the tenant cluster and each still names the platform cluster

#### Scenario: the cluster does not archive {#deployment/FR-2228/S2}
- **WHEN** the databases role renders the configuration of a tenant cluster and of the platform cluster with backups on
- **THEN** the first holds no `archive_mode` and no `archive_command` and the second holds both

#### Scenario: the pre-change dump skips it {#deployment/FR-2228/S3}
- **WHEN** a PostgreSQL package changes on a host whose clusters include a tenant cluster
- **THEN** the platform cluster is dumped, the tenant cluster is not, and the output says it was skipped

### Requirement: `deployment/FR-2229` - the backup host holds the repository behind a sftp-only account and a size cap

The `tenant_backup_target` role SHALL, when given the public key, create an account that can only run `internal-sftp` inside a root-owned chroot, authorize that key alone, and hold the repository on a filesystem image of `lagrange_tenant_backup_cap_gb` (default 10) gigabytes, so the repository cannot grow past the cap. It SHALL refuse to converge, changing nothing, when the host's free space is below the cap plus `lagrange_tenant_backup_floor_gb` (default 5) and the image does not yet exist.

#### Scenario: the account and the cap {#deployment/FR-2229/S1}
- **WHEN** the role converges with a key
- **THEN** sshd's drop-in for the account holds `ForceCommand internal-sftp`, `ChrootDirectory`, no forwarding and the key file alone, the image has the cap's size, and a second converge changes nothing

#### Scenario: no space {#deployment/FR-2229/S2}
- **WHEN** the free space is below the cap plus the floor and no image exists
- **THEN** the role fails naming both numbers and creates no account and no image
