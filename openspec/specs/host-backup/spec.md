# host-backup Specification

## Purpose
The backup a deploy takes, the escrow keys, and the restore and passphrase rules.

## Requirements

### Requirement: `deployment/FR-145` — a deploy takes the product's backup before setup

`release.sh activate` SHALL dump the product's database, through the unit the backups role installs, before it runs setup. A failed dump SHALL stop the deploy before setup, with the old release still serving. The unit SHALL exist exactly while backups are enabled, and with no unit the deploy SHALL proceed and say so. The dump SHALL cover only the deploying product, so that one product's failed dump stops no other product's deploy. `rollback` and `--no-start` run no setup and take no backup.

#### Scenario: the backup fails {#deployment/FR-145/S1}
- **WHEN** `release.sh activate` starts `<product>-backup-before-setup.service` and it fails
- **THEN** setup does not start, no slot starts, `current` still names the old release, and the error names the unit and the old release

#### Scenario: no backup unit on the host {#deployment/FR-145/S2}
- **WHEN** `release.sh activate` runs where `<product>-backup-before-setup.service` is not installed
- **THEN** the deploy proceeds through setup and its output says no backup was taken

#### Scenario: the unit follows the setting {#deployment/FR-145/S3}
- **WHEN** the backups role converges with `lagrange_backups_enabled` true for two products
- **THEN** each product has a unit whose `ExecStart` dumps that product alone, and the cutover account may start its own; with the setting false the role removes them

#### Scenario: a dump for one product leaves the other {#deployment/FR-145/S4}
- **WHEN** `<host>-product-dumps demo` runs on a host that also carries `shop`, whose dump would fail
- **THEN** it exits 0 having dumped only `demo`, while with no argument it dumps both and exits non-zero naming `shop`

### Requirement: `deployment/FR-146` — a rewrite of the release environment keeps the previous file through the overlap

A converge that changes `/etc/<product>/<product>.env` SHALL keep the file it replaced at `<product>.env.previous`, with the same mode and owner. The copy SHALL be removed by the first converge that changes nothing, once the file no longer holds a rename overlap. No task SHALL print the copy or its values.

#### Scenario: the file changes {#deployment/FR-146/S1}
- **WHEN** a converge rewrites the release environment
- **THEN** `<product>.env.previous` holds the replaced bytes at mode 0600 under the file's owner, and the output carries no value

#### Scenario: the overlap ends {#deployment/FR-146/S2}
- **WHEN** a converge changes nothing and the file holds no overlap marker
- **THEN** `<product>.env.previous` is gone, while a converge over a file that still holds the marker keeps it

### Requirement: `deployment/FR-149` — `mix host.escrow_init` sets up a product's escrow keys once

`mix host.escrow_init` SHALL create an operator and a recovery age key at mode 0600 in a directory outside the repository, and write `.sops.yaml` with their public keys in the form the `escrow` role reads. It SHALL refuse, changing nothing, when `.sops.yaml` or either key exists, or when the directory is inside the repository. It SHALL print the public keys, where the private files are, and the instruction to move them offline, and never a private key.

#### Scenario: a first run {#deployment/FR-149/S1}
- **WHEN** the task runs in a repository with no `.sops.yaml`
- **THEN** both key files exist at mode 0600, and a document sops encrypts under the written `.sops.yaml` opens with either key alone, leaving `digests` in clear

#### Scenario: a run over what exists {#deployment/FR-149/S2}
- **WHEN** `.sops.yaml` or a key file exists, or the key directory resolves inside the repository
- **THEN** the task fails naming it, and no file changes

#### Scenario: what it prints {#deployment/FR-149/S3}
- **WHEN** the task succeeds
- **THEN** the output holds both public keys, both private file paths and the instruction to move them offline, and no `AGE-SECRET-KEY`

### Requirement: `deployment/FR-148` — the escrow captures the operator's settings

The `escrow` tag SHALL capture each name in `lagrange_operator_settings` that the release environment sets, whether or not the name looks like a secret, under `secrets` as `ENV.<NAME>`, so a value a converge cannot regenerate returns on a new host. Its value SHALL be encrypted like every other value and no task SHALL print it. A name a converge derives stays out, whichever list holds it.

#### Scenario: a declared setting {#deployment/FR-148/S1}
- **WHEN** `lagrange_operator_settings` names a variable the release environment sets, and its name matches no secret pattern
- **THEN** the escrow holds `ENV.<NAME>` as ciphertext and the restore's seed of the environment returns the value

#### Scenario: an undeclared or derived name {#deployment/FR-148/S2}
- **WHEN** the release environment sets a variable no list declares, or a variable named in both `lagrange_operator_settings` and `lagrange_escrow_env_derived`
- **THEN** the escrow holds no key for it

### Requirement: `deployment/FR-201` — a restore refuses to generate a backup passphrase

With backups on, a restore SHALL NOT generate a secret that encrypts stored copies. When such a secret's file is missing, the restore SHALL stop before generating anything and name each one missing. A secret already on the host SHALL NOT stop it, and a converge that is not a restore SHALL still generate them on a fresh host.

#### Scenario: the escrow lacks passphrases {#deployment/FR-201/S1}
- **WHEN** a restore reaches the backup secrets with the `PGBACKREST_CIPHER_PASS` and `RESTIC_PASSWORD` files missing
- **THEN** it fails naming both, and no secret file is written

#### Scenario: the passphrases are on the host {#deployment/FR-201/S2}
- **WHEN** a restore reaches the backup secrets with every passphrase file present and an access key missing
- **THEN** it does not refuse, and the access key is generated

#### Scenario: a converge on a fresh host {#deployment/FR-201/S3}
- **WHEN** a converge that is not a restore reaches the backup secrets with no file present
- **THEN** it does not refuse, and every secret is generated

### Requirement: `deployment/FR-211` — a host that holds backups refuses to generate a new passphrase

With backups on, a converge SHALL NOT generate a secret that encrypts stored copies when the file that carries that secret to its tool is already on the host. `PGBACKREST_CIPHER_PASS` is carried by `pgbackrest.conf`, `RESTIC_PASSWORD` by the restic environment, and `RCLONE_CRYPT_PASSWORD` and `RCLONE_CRYPT_SALT` by the rclone environment. The converge SHALL stop before any secret is generated and before any of those files is rewritten, name each secret and file, and point at the escrow or the restore page. A secret on the host, or one whose file is not on the host, SHALL NOT stop it, and `--check` SHALL NOT refuse.

#### Scenario: a carrying file without its secret {#deployment/FR-211/S1}
- **WHEN** a converge reaches the backup secrets with `pgbackrest.conf`, the restic environment or the rclone environment present and the matching secret file missing
- **THEN** it fails naming that secret and file, the escrow and the restore page, no secret file is written, and the file is unchanged

#### Scenario: the secrets are on the host {#deployment/FR-211/S2}
- **WHEN** a converge reaches the backup secrets with all three files and every passphrase file present and an access key missing
- **THEN** it does not refuse, the access key is generated, and each passphrase keeps its value

#### Scenario: a fresh host {#deployment/FR-211/S3}
- **WHEN** a converge reaches the backup secrets with a passphrase's file and its secret file both missing
- **THEN** it does not refuse and that passphrase is generated, whichever other files exist

#### Scenario: a check {#deployment/FR-211/S4}
- **WHEN** `--check` reaches the backup secrets with a carrying file present and its secret file missing
- **THEN** it does not refuse and writes nothing

### Requirement: `deployment/FR-212` — a host that has converged refuses to replace a secret its data or logins depend on

A row of `lagrange_generated_secrets` marked `irreplaceable` holds stored data or a login the host cannot reset by writing its file. When `lagrange_restore_env_file` exists and a marked row has no secret file, a converge that is not a restore SHALL stop before any secret is generated, after renamed files have been adopted, and name each secret and the environment file, the escrow and the restore page. An unmarked row, or one with `irreplaceable: false`, SHALL NOT stop it, a host without that file SHALL still generate, a restore SHALL NOT refuse here, and `--check` SHALL NOT refuse.

#### Scenario: a marked secret is missing {#deployment/FR-212/S1}
- **WHEN** a converge reaches the generated secrets with the release environment present and a marked row's file missing
- **THEN** it fails naming that secret, the file, the escrow and the restore page, no secret file is written, and the environment is unchanged

#### Scenario: a renamed file still counts as held {#deployment/FR-212/S2}
- **WHEN** a marked row's file is missing and its former file under `lagrange_env_renames` exists
- **THEN** the file is adopted, the converge does not refuse, and the row keeps the former value

#### Scenario: only unmarked rows are missing {#deployment/FR-212/S3}
- **WHEN** the release environment is present, every marked file is present and an unmarked file is missing
- **THEN** it does not refuse, the unmarked secret is generated, and each marked secret keeps its value

#### Scenario: a fresh host {#deployment/FR-212/S4}
- **WHEN** a converge reaches the generated secrets with no release environment and no secret file
- **THEN** it does not refuse and every secret is generated

#### Scenario: a check {#deployment/FR-212/S5}
- **WHEN** `--check` reaches the generated secrets with the release environment present and a marked file missing
- **THEN** it does not refuse and writes nothing

#### Scenario: a restore {#deployment/FR-212/S6}
- **WHEN** a restore reaches the generated secrets with the environment it seeded present and a marked file the escrow lacks
- **THEN** this refusal does not fire, and `lagrange_restore_required_secrets` stays the restore's guard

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

### Requirement: `deployment/FR-2025` - a host's mirrors and databases leave it every day, checked

`lagrange-host-backup` SHALL write, under the target path, a directory named for the UTC day holding `git/<name>.bundle` for every bare repository under the mirror root that holds a ref, `pg/globals.sql` from `pg_dumpall --globals-only` and `pg/<database>.dump` in custom format for every database that allows connections and is no template, and `SHA256SUMS`. Each bundle SHALL pass `git bundle verify` and each dump `pg_restore --list` before it is sent; the target SHALL check `SHA256SUMS` before the day's directory takes its name, and then SHALL keep only the newest 7 day directories, leaving any other entry. A repository with no ref SHALL be named in the event and not fail the run. A host whose Postgres does not answer SHALL send its repositories and say so. Each run SHALL append one JSON event (`host_backup`, `status` `ok` or `failed`, the day, the counts and each failure) and print it; a failed step SHALL not stop the others, and SHALL make the run exit 1.

#### Scenario: one run {#deployment/FR-2025/S1}
- **GIVEN** bare repositories `lagrange.git` and `products/resher.git` with a commit each, an empty `fresh.git`, and databases `app` and `shop`
- **WHEN** the backup runs
- **THEN** the day's directory on the target holds `git/lagrange.bundle` and `git/products__resher.bundle`, each verified by `git bundle verify`, and `pg/globals.sql`, `pg/app.dump` and `pg/shop.dump`, `SHA256SUMS` checks there, no `.part` directory remains, and one event says `ok`, 2 repositories, 2 databases and `fresh` empty

#### Scenario: seven days are kept {#deployment/FR-2025/S2}
- **GIVEN** a target holding eight older day directories and a directory `notes`
- **WHEN** the backup runs
- **THEN** the target holds today, the six newest older days and `notes`

#### Scenario: a dump that cannot be read back {#deployment/FR-2025/S3}
- **GIVEN** database `shop` whose dump `pg_restore --list` refuses
- **WHEN** the backup runs
- **THEN** it exits 1 naming `shop`, the target still receives the bundle, `globals.sql` and `app.dump` but no `shop.dump`, and the event says `failed`

#### Scenario: no Postgres answers {#deployment/FR-2025/S4}
- **GIVEN** a host whose Postgres does not answer
- **WHEN** the backup runs
- **THEN** it sends the bundles, says no local Postgres answers, exits 0, and the event counts 0 databases

### Requirement: `deployment/FR-2026` - the loop play installs the daily backup from host variables

The `host_backup` role SHALL run in the loop play. With `lagrange_host_backup_target` set, it SHALL make the SSH key `lagrange_host_backup_key` once, print the line the target must authorize, and install `lagrange-host-backup`, its environment file (target, key, mirror root, 7 days kept), a root oneshot service and a persistent daily timer; a second converge SHALL change nothing. With no target it SHALL install nothing, stop the timer if one exists, and print which variable to set. The repository SHALL hold no target and no key.

#### Scenario: a target installs the backup {#deployment/FR-2026/S1}
- **GIVEN** `lagrange_host_backup_target` `loop@217.194.148.240:/srv/backup/130`
- **WHEN** the role runs twice
- **THEN** the first run prints the public key for `loop@217.194.148.240`, writes the environment file, the service and a timer at `03:30` daily, and the second run reports `changed=0` with the same key

#### Scenario: no target {#deployment/FR-2026/S2}
- **GIVEN** no `lagrange_host_backup_target`
- **WHEN** the role runs
- **THEN** it prints that `lagrange_host_backup_target` is not set and writes no script, key or unit
