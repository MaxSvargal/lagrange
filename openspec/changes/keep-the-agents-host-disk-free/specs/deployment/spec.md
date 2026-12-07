## ADDED Requirements

### Requirement: `deployment/FR-1682` - an hourly disk keeper removes what the host rebuilds

The loop_host role SHALL install, with no hand step, a `lagrange-disk-keeper` script, a oneshot service run as root and an hourly persistent timer. One pass SHALL empty the apt cache, run `docker builder prune --force` and `docker image prune --force` against the system engine's socket and every rootless engine's socket under `/run/user/*/docker.sock` (never a volume, a container or a tagged image), skip with one line `skipped: no engine at SOCKET` and no failure a socket no engine answers within 10 seconds, remove core dumps older than `lagrange_disk_keeper_core_days` (default 3) and `*.log` files older than `lagrange_disk_keeper_log_days` (default 14) under each directory of `lagrange_disk_keeper_logs` (by default each loop account's `~/loops/logs`, `~/orch` and `~/lanes`), and print for each step the MiB it removed, the sum of the sizes it deleted and never a change in free space. A path that vanishes while a step walks it SHALL be no failure. A step that fails SHALL be written to the journal at warning level and the other steps SHALL still run; the pass then exits 1. The build caches of quiet worktrees stay with the worktree sweep (`deployment/FR-1622`), `/tmp` with the tmpfiles rules and the journal with its ceiling (`deployment/FR-357`). No `/tmp` sweep of the role SHALL remove `/tmp/mix_lock_*` (a Mix build lock, whose holder keeps a socket and no file inside) or a top entry of `/tmp` a live process has as its cwd or an open file: the tmpfiles rules keep `/tmp/mix_lock_*`, each keeper pass first rewrites `lagrange_disk_keeper_held` (default `/run/tmpfiles.d/lagrange-held-tmp.conf`) with one `x` line per held entry, and the scratch sweep (`deployment/FR-357`) skips an entry of its own that a live process of the account holds. The keeper itself removes nothing under `/tmp`.

#### Scenario: one pass {#deployment/FR-1682/S1}
- **GIVEN** a system and a rootless engine socket, a log 20 days old, a log 2 days old, a 20-day-old file that is not a log, a core dump 5 days old and one 1 day old
- **WHEN** the keeper runs
- **THEN** the apt cache is cleaned, both engines' build caches and dangling images are pruned and nothing else, the old log and the old core dump are gone, the three others remain, and each step prints the MiB it deleted

#### Scenario: a failed step {#deployment/FR-1682/S2}
- **GIVEN** an engine whose prune fails and an old log
- **WHEN** the keeper runs
- **THEN** it writes `<4>lagrange-disk-keeper: container cache of SOCKET failed`, still removes the old log, and exits 1

#### Scenario: a socket with no engine {#deployment/FR-1682/S6}
- **GIVEN** a system engine socket that no engine answers and a live rootless engine
- **WHEN** the keeper runs
- **THEN** it prints `skipped: no engine at SOCKET` for the system socket, prunes only the rootless engine, reports no failure and exits 0

#### Scenario: paths vanish during a pass {#deployment/FR-1682/S7}
- **GIVEN** a log directory whose worktrees another process removes and recreates while the keeper walks it, and an old log elsewhere
- **WHEN** the keeper runs
- **THEN** it reports no failure, prints no negative number, removes the old log and exits 0

#### Scenario: the role installs it {#deployment/FR-1682/S3}
- **GIVEN** the role with two loop accounts
- **WHEN** it plays `disk_keeper.yml`
- **THEN** the script is executable, the service passes the path, the two ages and each account's log directories, the timer is `hourly` and persistent, and the health service passes `--disk-floor` with the role's default of 20

#### Scenario: a held lock and a held entry outlive the age rule {#deployment/FR-1682/S4}
- **GIVEN** under a temporary root, `mix_lock_user1001/abc/lock_0`, `held-x/f` and `old-y/f`, all 5 days old, and a live process whose cwd is `held-x`
- **WHEN** the keeper writes its held file and `systemd-tmpfiles --clean` runs the role's age rule and keep list over that root with the held file
- **THEN** the held file names only `held-x`, `lock_0` and `held-x/f` remain, and `old-y/f` is gone

#### Scenario: the scratch sweep keeps a held entry {#deployment/FR-1682/S5}
- **GIVEN** two `gl-*` directories of the account, 2 days old, one the cwd of a live process
- **WHEN** the scratch sweep runs with a 1440-minute age
- **THEN** the held one remains and the other is gone
