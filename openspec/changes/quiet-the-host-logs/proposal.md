## Why

(Evidence: `## Evidence` below; code in `packages/lagrange_host/priv/ansible/roles/`.)

The owner, 2026-12-06 (translated): "I agree with all the proposals, take them all into specs and implementation." The proposal was to stop the host's services from writing a connection line per request.

Measured on production host 130 on 2026-12-06 (read only): the disk is 119G with 1.7G free and syslog grows about 450M a day. pgbouncer logs every connection and every disconnection, and no role manages its configuration. stunnel (the loopback TLS front of the backup bucket) logs each connection at its default level, and garage logs more than warnings on that host. The hourly logrotate drop-in that just landed (commit `7fcecedd18`, `roles/base/tasks/journal.yml`) bounds the files; it does not stop the noise being written, and a bounded noisy log still costs the disk its 100M cap four times over and hides the lines that matter.

## What Changes

- **pgbouncer logs no connections by default (`deployment/FR-2216`).** The databases role writes `log_connections = 0` and `log_disconnections = 0` into `/etc/pgbouncer/pgbouncer.ini` when that file exists, reloads pgbouncer when they changed, and reads the values back. Host variables `lagrange_pgbouncer_log_connections` and `lagrange_pgbouncer_log_disconnections` (default 0) let a host turn them on.
- **stunnel and garage log at warning or above (`deployment/FR-2216`).** The backup TLS front's configuration sets `debug = warning`; the garage unit carries `RUST_LOG=warn` and the converge reads the running unit's environment back, so a host whose unit predates the template is corrected.
- **The converge proves it.** Each setting has a read-back task that fails the converge naming the setting when the live value differs.

## Non-Goals

- Rotation and size caps of the files (`prune-releases-and-cap-syslog-on-the-host` and commit `7fcecedd18` own them).
- Stopping rsyslog from copying the journal.
- Any other service's log level.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `deployment`: adds `deployment/FR-2216`.

## Impact

- `packages/lagrange_host`: the `databases` role (a pgbouncer log task), the `backups` role (the stunnel template), the `objects` role (the garage read-back), their tests.
- Apps: lagrange_host.
- A host applies the settings on its next converge; nothing restarts but a pgbouncer reload.

## Consumers

- Every host converged from `lagrange_host` (Axonn, Reelsberry, the loop host): pgbouncer's connection lines leave the journal and syslog.
  Cost: an operator reading a connection problem turns the two variables on for the duration.
  Escape hatch: `lagrange_pgbouncer_log_connections: 1`.

## Evidence

- Measured on production host 130, 2026-12-06, read only: disk 119G, 1.7G free; syslog about +450M a day; pgbouncer logs every connection and disconnection with a config no role manages; stunnel and garage noisy.
- Commit `7fcecedd18`: pgbouncer's per-connection lines pushed `/var/log/syslog` to 744M in a day on the Axonn host.
