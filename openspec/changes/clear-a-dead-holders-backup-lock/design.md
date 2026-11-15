## Context

restic takes a lock in the repository for each command: `backup` and `restore` a shared lock, `forget`, `prune` and `check` an exclusive-or-any-lock refusal (the stub in `backups_restic_locks_test.exs` models restic 0.16.4: forget, prune and check are refused by any lock). A killed run leaves its lock behind. `--retry-lock 6h` waits for a lock to be released, but never judges a lock stale, so a dead holder blocks the prune for the whole wait and the unit fails.

`restic unlock` without `--remove-all` removes only stale locks: the lock was written on this host and its PID is no longer running, or it was not refreshed past restic's stale age (30 minutes; a live run refreshes every 5). That is exactly the rule the person applied by hand.

## Decisions

### D1. One helper, run before each locking step

A root script `/usr/local/sbin/<product>-restic-unlock <signal>`, rendered by the files task beside the snapshot and prune scripts (same sha1 skip, mode 0755, in the same loop). The snapshot runs it once before `backup`; the prune runs it before `forget`, before `prune` and before `check`, because each step can wait for hours and a holder can die in between.

### D2. Name what was removed

The helper reads `restic list locks --no-lock` before and after `restic unlock`. The difference is the removed set. For each id it reads `restic cat lock <id> --no-lock` for PID, host and creation time and logs `logger -t <product>-backup -p user.warning "signal=<signal> state=lock-cleared lock=<id> pid=<pid> host=<host> created=<time>"`. It logs nothing when the set is empty. The listing and cat steps use `--no-lock` so the helper itself never blocks on a lock.

### D3. Never `--remove-all`; fail with a cause

The helper has no flag that widens removal. When `restic unlock` exits non-zero, the helper writes `restic unlock failed: <first line of stderr>` to `<state_dir>/<signal>.detail` and exits 1; `set -e` in the caller stops the unit and `<product>-backup-signal fail-<signal>` prints the detail, as for the other failed units. A failed listing counts as an unlock failure.

### D4. Test model

The stub restic gains a third field in the held file, `holder`: `live` (default, so existing tests keep their meaning) or `dead`. `unlock` removes the lock only when the holder is `dead`; `list locks` prints the lock id while it exists; `cat lock` prints a JSON document with `pid`, `hostname` and `time`. The existing "every restic step names its lock" test counts restic lines that mention `cat`, so its list gains the helper's `cat lock` and `list locks` lines as the only other `--no-lock` exceptions.

## Enforcement

- `deployment/FR-411/S1` to `S4`: `packages/lagrange_host/test/backups_restic_locks_test.exs`, the rendered scripts over the extended stub.
- The molecule `backups` scenario verifies the helper is installed with mode 0755 and a second converge changes nothing.

## Open questions

- The drill restore (`product-restore-drill.j2`, a Python script) and `product-restore.j2` hold shared locks and are not refused by a stale shared lock, so they are left alone. A stale exclusive lock would still block them for 6 h; the proposal's recommendation is to add the helper to them in a follow-up change once this one has run on Axonn.
- The signal line's `state=lock-cleared` is new. The status reader must show it as `ok` with a note rather than `units failed`; the first task checks how the reader treats an unknown state and adds the case if it does not.

## Decisions recorded at implementation

- The drill restore and the operator `restore files` stay out of this change; adding the helper to them is a follow-up once Axonn confirms the prune recovers (orchestrator pick, 2026-11-16).
- Task 2.1 checks the status reader. `lagrange-status` matches signal lines with `state=(ok|fail)` only, so a `state=lock-cleared` line is ignored and the last ok or fail of the unit decides. A test case in `lagrange_status_test.exs` pins this; no reader change.
- A lock that goes stale while a step is already waiting on it stays a non-goal; the next run's helper clears it (orchestrator pick, 2026-11-16).
- The callers run the helper through `lagrange_backup_unlock` (default `/usr/local/sbin/<product>-restic-unlock`) so the tests can point them at the rendered helper.
- The helper reads each lock with `cat lock` before `restic unlock`, because the lock is gone afterwards; the removed set is the listing before minus the listing after.
