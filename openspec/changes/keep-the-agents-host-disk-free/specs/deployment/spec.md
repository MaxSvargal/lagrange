## ADDED Requirements

### Requirement: `deployment/FR-1673` - an hourly disk keeper removes what the host rebuilds

The loop_host role SHALL install, with no hand step, a `lagrange-disk-keeper` script, a oneshot service run as root and an hourly persistent timer. One pass SHALL empty the apt cache, run `docker builder prune --force` and `docker image prune --force` against the system engine's socket and every rootless engine's socket under `/run/user/*/docker.sock` (never a volume, a container or a tagged image), remove core dumps older than `lagrange_disk_keeper_core_days` (default 3) and `*.log` files older than `lagrange_disk_keeper_log_days` (default 14) under each directory of `lagrange_disk_keeper_logs` (by default each loop account's `~/loops/logs`, `~/orch` and `~/lanes`), and print for each step the MiB it freed. A step that fails SHALL be written to the journal at warning level and the other steps SHALL still run; the pass then exits 1. The build caches of quiet worktrees stay with the worktree sweep (`deployment/FR-1622`), `/tmp` with the tmpfiles rules and the journal with its ceiling (`deployment/FR-357`).

#### Scenario: one pass {#deployment/FR-1673/S1}
- **GIVEN** a system and a rootless engine socket, a log 20 days old, a log 2 days old, a 20-day-old file that is not a log, a core dump 5 days old and one 1 day old
- **WHEN** the keeper runs
- **THEN** the apt cache is cleaned, both engines' build caches and dangling images are pruned and nothing else, the old log and the old core dump are gone, the three others remain, and each step prints the MiB it freed

#### Scenario: a failed step {#deployment/FR-1673/S2}
- **GIVEN** an engine whose prune fails and an old log
- **WHEN** the keeper runs
- **THEN** it writes `<4>lagrange-disk-keeper: container cache of SOCKET failed`, still removes the old log, and exits 1

#### Scenario: the role installs it {#deployment/FR-1673/S3}
- **GIVEN** the role with two loop accounts
- **WHEN** it plays `disk_keeper.yml`
- **THEN** the script is executable, the service passes the path, the two ages and each account's log directories, the timer is `hourly` and persistent, and the health service passes `--disk-floor` with the role's default of 20
