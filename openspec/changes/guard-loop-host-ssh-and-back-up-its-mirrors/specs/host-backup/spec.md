## ADDED Requirements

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
