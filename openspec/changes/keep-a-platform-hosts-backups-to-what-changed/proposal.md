## Why

On 2026-12-06 the root disk of `axonn-prod` filled and both PostgreSQL clusters stopped; Axonn and Reelsberry were down until space was freed by hand. The backups bucket, on the same disk, held 37 GB:

- Each daily differential of the `platform` stanza was as large as the full backup (about 5 GB before compression). pgBackRest copies a changed file whole, and a table written every minute and pruned every day, such as `observability_rollups`, changes every 1 GB segment between backups.
- The `platform` cluster wrote about 17 MB of WAL a minute with little row traffic. Most of it was full-page images after each checkpoint, stored uncompressed because `wal_compression` is off, and every segment is archived and kept for the retention period (`## Evidence` in the design; the templates are `packages/lagrange_host/priv/ansible/roles/databases/templates/cluster.conf.j2` and `packages/lagrange_host/priv/ansible/roles/backups/templates/pgbackrest.conf.j2`).

## What Changes

- With backups on, every cluster's configuration sets `wal_compression = zstd`.
- `pgbackrest.conf` sets `repo1-bundle=y` and `repo1-block=y`, so a differential stores the changed blocks of a file instead of the whole file.

## Non-Goals

- Partitioning or shortening observability rollups: `keep-machine-records-in-day-partitions-and-rollups` and `prune-observability-rollups-from-one-module` own them.
- A longer `checkpoint_timeout`: fewer full-page images, but longer crash recovery.
- Moving the backups bucket off the host.

## Impact

- `packages/lagrange_host/priv/ansible/roles/databases/templates/cluster.conf.j2`.
- `packages/lagrange_host/priv/ansible/roles/backups/templates/pgbackrest.conf.j2`.
- `packages/lagrange_host/test/backups_size_test.exs`.

## Consumers

- Axonn: `ops/ansible/inventory/hosts.yml` keeps backups on for
  axonn-prod (the role default `lagrange_backups_enabled: true`), so its
  platform and product clusters take the new settings on the next
  converge after the pin bump.
  Cost: a converge restarts each cluster once, and zstd costs some CPU
  per full-page image. The first differential after the change still
  copies whole files; block maps start with the next backup.
  Escape hatch: `lagrange_backups_enabled: false` renders neither
  setting; restores read bundled and block-incremental backups with the
  same `pgbackrest restore`.
- Reelsberry, RESHER: their hosts take the same templates with no
  inventory change.
  Cost: the same single cluster restart on their next converge.
  Escape hatch: the same `lagrange_backups_enabled` switch.
