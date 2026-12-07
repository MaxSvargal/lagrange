# Design

Both settings sit in templates the roles already render: `wal_compression`
inside the `lagrange_backups_enabled` branch of `cluster.conf.j2`, so a
cluster without archiving keeps PostgreSQL's default, and `repo1-bundle`,
`repo1-block` in the `[global]` section of `pgbackrest.conf.j2`, next to
`compress-type=zst`. Block incremental needs bundling; `pgbackrest restore`
reads both with no option.

## Evidence

- `df -h /` on `axonn-prod`, 2026-12-06 23:49Z: 0 bytes free; PostgreSQL
  logged `No space left on device` and stopped both clusters.
- `pgbackrest info --stanza=platform`, 2026-12-07: each daily `diff` about
  the size of the weekly `full`; the bucket held 37.1 GB.
- `pg_stat_wal` on the `platform` cluster: about 17 MB of WAL a minute,
  `wal_fpi` the larger part of `wal_records` bytes; `SHOW wal_compression`
  returned `off`.
- `observability_rollups` is 4.7 GB of per-minute rows pruned daily, so
  every 1 GB segment changes between two backups.

## Forward review

### Related changes

- `keep-machine-records-in-day-partitions-and-rollups` and
  `prune-observability-rollups-from-one-module`: fewer rewritten segments;
  this change makes a rewritten segment cost its changed blocks either way.

### Options

Two-way door: both settings revert with a converge. A longer
`checkpoint_timeout` cuts full-page images too but lengthens crash
recovery; `lz4` compresses faster but less, and WAL volume, not CPU, filled
the disk.

### Load and time budget

zstd on each full-page image costs some CPU on write; block incremental
adds a block map per file to each backup.

### Complexity

Three template lines.

### Resource bounds

Archived WAL and differentials shrink; no new storage.

### Recursion and re-entry

None.

### Failure and degraded mode

The first differential after the change still copies whole files. A
converge restarts each cluster once, as any configuration change does.

### Security and tenancy

None: the repository stays encrypted with the same cipher.

### Public interface

None.

### Observability

`pgbackrest info` sizes and the host's disk alert.

### Second and third step

None planned.
