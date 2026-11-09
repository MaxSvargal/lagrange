## Why

`deployment/FR-042/S1` and `deployment/FR-094/S3` in `ops/test/platform/backups_container_test.exs` failed once on the dev server with `tenants: the WAL archive has a hole: recovery stopped at 0/4009160, missing ... (restore point drill-20261108005311)` and passed when rerun alone.

The restore drill (`product-restore-drill.j2`) creates its restore point and runs `pg_switch_wal()`, then sleeps `STATS_FLUSH_SECONDS` and restores. `archive_command` ships a segment asynchronously, so under write load, with the archiver busy on earlier segments, the segment holding the restore point can still be on the primary when recovery starts. Recovery then ends at the last archived segment and the drill reports a hole that is not one. The 11-second sleep is for the statistics flush; it only sometimes covered the archiver. A person running the drill on a busy host meets the same race.

## What Changes

- After `pg_switch_wal()`, the drill waits until `pg_stat_archiver.last_archived_wal` reaches the segment `pg_walfile_name` gives for the restore point's LSN, polling once a second, bounded by `LAGRANGE_DRILL_ARCHIVE_WAIT_SECONDS` (default 300).
- When the bound passes, the drill fails naming the cluster, the segment, the restore point and the last archived segment, instead of restoring into a false hole.
- A real hole (a missing segment in the archive) still fails as before (`LagrangeHost/restore-drill-wal-hole`).

## Non-Goals

- Retrying the restore, or lengthening the stats-flush sleep.
- Changing `archive_timeout` or `archive_command`.

## Impact

- `packages/lagrange_host/priv/ansible/roles/backups/templates/product-restore-drill.j2`.
- `packages/lagrange_host/test/backups_drill_archive_wait_test.exs`.

## Consumers

- `<product>-restore-drill.service` on every host with backups, weekly. Cost: waits for the archiver, normally under a few seconds. Escape hatch: `LAGRANGE_DRILL_ARCHIVE_WAIT_SECONDS`.
- `ops/test/platform/backups_container_test.exs` drill scenarios, which no longer race the archiver.
