## ADDED Requirements

### Requirement: `deployment/FR-411` - a backup step clears a lock whose holder is gone before it takes the repository

With backups on, the role SHALL install `<product>-restic-unlock` (root, mode 0755) and the files snapshot and the files prune SHALL run it before each restic step that takes a repository lock: `backup`, `forget`, `prune` and `check`. The helper SHALL run `restic unlock` and SHALL NOT pass `--remove-all`, so only a lock whose holder PID is gone on this host, or which was not refreshed past restic's stale age, is removed. For each lock it removed it SHALL log one `signal=` line at warning priority naming the lock id, holder PID, host and creation time, and SHALL log nothing when it removed none. A lock whose holder is alive SHALL be kept and the step SHALL wait on `--retry-lock` as before. When `restic unlock` or the lock listing fails, the helper SHALL write `restic unlock failed: <reason>` to the unit's detail file and exit non-zero, so the unit fails with that cause. A second converge SHALL change nothing.

#### Scenario: a stale lock from a dead PID is cleared and the prune runs {#deployment/FR-411/S1}
- **GIVEN** the repository holds a lock whose holder PID no longer runs, created 38 hours ago
- **WHEN** the files prune runs
- **THEN** the lock is removed, one `signal=` line names its id, PID, host and time, and `forget`, `prune` and `check` run and exit 0

#### Scenario: a live lock is kept and the prune waits {#deployment/FR-411/S2}
- **GIVEN** a drill restore holds a lock and its PID is running
- **WHEN** the files prune runs
- **THEN** the lock is not removed, no `signal=` line is logged, and `forget` waits on `--retry-lock` and runs once the lock is released

#### Scenario: an unlock that fails fails the unit with a named cause {#deployment/FR-411/S3}
- **GIVEN** `restic unlock` exits non-zero
- **WHEN** the files prune or the files snapshot runs
- **THEN** no locking restic step runs, the script exits non-zero, and the unit's detail file reads `restic unlock failed:` followed by the reason

#### Scenario: no step widens the removal {#deployment/FR-411/S4}
- **GIVEN** the rendered snapshot, prune and unlock scripts
- **WHEN** every restic call in them is read
- **THEN** none passes `--remove-all`, the unlock, listing and cat calls pass `--no-lock` where they read, and the snapshot runs the helper once before `backup` while the prune runs it before each of `forget`, `prune` and `check`
