## Context

See proposal.md, Why. `capture/2` in `product-restore-drill.j2` records production's state, creates `pg_create_restore_point('drill-<stamp>')`, calls `pg_switch_wal()` and sleeps for the statistics flush. `restore/4` then runs `<product>-restore cluster <name> --point drill-<stamp>`, which recovers from the pgBackRest archive only.

## Decisions

### D1. Wait on the archiver, not the clock

`pg_create_restore_point` returns the restore point's LSN. After the switch, the drill reads `pg_walfile_name(lsn)` and polls `select last_archived_wal from pg_stat_archiver` until it is a 24-hex segment name greater than or equal to that segment. The archiver ships segments in order, so reaching the restore point's segment means every earlier segment since the backup is archived too. Alternative: a longer sleep. Rejected: it only moves the race.

### D2. A bound that fails with a name

The wait ends at `LAGRANGE_DRILL_ARCHIVE_WAIT_SECONDS` (default 300, five times `archive_timeout`). On expiry the drill raises `Failed` naming the cluster, the segment, the restore point and the last archived segment, so a stuck `archive_command` reads as that and not as a hole in the archive. Alternative: ignore the bound and restore anyway. Rejected: it reports a hole that is not one.

### D3. Test through the rendered script

`backups_drill_archive_wait_test.exs` renders the template as `backups_restic_locks_test.exs` does, runs `wait_archived` under `python3 -I` with a fake `psql` and clock, and asserts the polls and the failure message. The container scenarios (`ops/test/platform/backups_container_test.exs`) need Docker and stay as the end-to-end check.
