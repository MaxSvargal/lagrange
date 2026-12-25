## ADDED Requirements

### Requirement: `deployment/FR-12242` - a dead process's lock never keeps a loop checkout bare

The role and the health collector SHALL repair a bare loop checkout (`deployment/FR-2625`) through one shared helper. Before the repair it SHALL remove, as the checkout's account, each lock file at the top of the checkout's git directory that is empty, older than 30 minutes and held open by no process. It SHALL leave any other lock, and when one stops the repair, SHALL name that lock and whether a process holds it. A mix command of a loop host SHALL run without the `GIT_DIR`, `GIT_WORK_TREE` and `GIT_COMMON_DIR` it inherits, so a `git init` under a git hook marks no checkout bare.

#### Scenario: a stale lock goes and the checkout is repaired {#deployment/FR-12242/S1}
- **GIVEN** a loop checkout with `core.bare = true` and an empty `config.lock` 31 minutes old that no process holds
- **WHEN** the repair runs
- **THEN** the lock is gone, `core.bare` is `false` and the line reads `repaired PATH`

#### Scenario: a fresh or held lock stays {#deployment/FR-12242/S2}
- **GIVEN** the checkout of S1 with a lock 5 minutes old, and then with one 31 minutes old that a process holds open
- **WHEN** the repair runs on each
- **THEN** the lock stays and the line `unrepaired PATH` names it as fresh, and then as held

#### Scenario: a git init under a hook leaves the repository alone {#deployment/FR-12242/S3}
- **GIVEN** a mix command that runs `git init` in another directory, started with the `GIT_DIR` of a linked worktree
- **WHEN** it runs through the loop host's `mix`
- **THEN** the new repository exists and `core.bare` of the shared one is still `false`

### Requirement: `deployment/FR-12243` - a converge's setup waits for no seat and ends

The setup a converge runs in a checkout SHALL wait for no lane-gate seat, fallback slot or room, and SHALL end within `lagrange_loop_setup_limit_s` (540 seconds) in all, whatever the load of the host. A setup that fails or reaches the limit SHALL name its step in the converge's output, SHALL leave no stamp and SHALL NOT fail the converge. The host settings that need no build, the verdict stream, the disks' scheduler, the session sweep, the pool users' sudoers files and the shells' busy-wait profile, SHALL be applied before the loop owner's setup.

#### Scenario: the setup ends with every slot taken {#deployment/FR-12243/S1}
- **GIVEN** a check host that takes no run, every fallback slot held and the disk under its floor
- **WHEN** the role's setup runs in a checkout
- **THEN** it starts at once and ends with `mix lagrange.loop setup` run here

#### Scenario: a step past the limit is stopped and named {#deployment/FR-12243/S2}
- **GIVEN** a setup whose second step hangs
- **WHEN** the limit passes
- **THEN** the step is stopped, no later step runs, and the last line names the step and the limit

#### Scenario: settings that need no build come first {#deployment/FR-12243/S3}
- **GIVEN** the role's task list
- **WHEN** it is read
- **THEN** each of the five settings comes before the loop owner's checkouts and setup
