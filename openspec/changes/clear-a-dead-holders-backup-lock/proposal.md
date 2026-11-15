## Why

`axonn-backup-files-prune.service` has failed on the Axonn production host since 2026-11-15 04:30 (MEASURED 2026-11-16): `unable to create lock in backend: repository is already locked by PID 1271334 ... lock was created at 2026-11-13 20:30:01 (38h ago)`. PID 1271334 no longer runs. The prune waits 6 h on `--retry-lock`, then fails; the status reader shows `units failed`, and `mix host.deploy` exits 3 after a good cutover. Nothing in the role clears a lock whose holder is gone, so a killed restore, drill or snapshot stops the weekly prune, and every later prune, until a person runs `restic unlock` on the host.

The repository lock is taken by the backup units the `backups` role installs; the clearing step is `packages/lagrange_host/priv/ansible/roles/backups/templates/product-restic-unlock.j2:2`.

## What Changes

- The role installs one small root helper, `<product>-restic-unlock`, and the files snapshot and the files prune run it before each restic step that takes a repository lock (`backup`, `forget`, `prune`, `check`).
- The helper runs `restic unlock` without `--remove-all`, which removes only stale locks (the holder PID is gone on this host, or the lock was not refreshed for restic's stale age). It lists the locks before and after and logs one `signal=` line per lock it removed, naming the lock id, holder PID, host and creation time.
- When the unlock itself fails, the unit fails with a named cause written to the unit's detail file, so the status reader prints it.
- A live lock (a drill restore running) is kept, and the step waits on `--retry-lock` as today.

## Non-Goals

- `restic unlock --remove-all`, or any removal of a lock whose holder is alive or was refreshed recently.
- Changing `lagrange_backup_restic_lock_wait`, the schedule of the units, or the pgBackRest and rclone steps.
- Clearing a lock that goes stale while a step is already waiting on it; the next run's helper clears it.
- The drill restore and the operator `restore files`: they hold shared locks and are not blocked by one stale lock the way forget, prune and check are (see the design's open question).

## Impact

- `packages/lagrange_host`: `priv/ansible/roles/backups/tasks/files.yml`, `templates/product-files-prune.j2`, `templates/product-files-snapshot.j2`, new `templates/product-restic-unlock.j2`, `test/backups_restic_locks_test.exs`, `priv/ansible/molecule/backups/verify.yml`.
- Capability: `deployment`.

## Consumers

- The weekly prune on hosts with backups on, `packages/lagrange_host/priv/ansible/roles/backups/templates/product-files-prune.j2` (Axonn today): the weekly prune recovers by itself after a killed run, and the status reader returns to `ok` on the next scheduled run.
  Cost: a lock held by a crashed run on another host is cleared only after restic's stale age; a lock that is stale by PID on this host is cleared at once.
  Escape hatch: `restic unlock` by hand stays valid; the helper never needs it.

- The operator reading `packages/lagrange_host/lib/mix/tasks/host.status.ex` and the exit code of `packages/lagrange_host/lib/mix/tasks/host.deploy.ex`: a stale lock no longer turns a good cutover into exit 3.
  Cost: a `signal=` line with `state=lock-cleared` appears in the journal and the reader must not count it as a failure.
  Escape hatch: none needed; the line is informational.
