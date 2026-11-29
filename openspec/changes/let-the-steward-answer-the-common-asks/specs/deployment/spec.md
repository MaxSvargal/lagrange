## ADDED Requirements

### Requirement: `deployment/FR-1622` - a role timer drops the build caches of quiet worktrees

The `loop_host` role SHALL install and enable, for each loop account with a
checkout, a `lagrange-worktree-sweep` user timer (every 30 minutes) whose
service runs `mix lagrange.loop sweep --roots ROOTS --quiet-hours 3` over the
lane, train and loop worktree roots. The sweep SHALL drop the `_build` and
`deps` of each git worktree directly under a root that is quiet for 3 hours
(directory, entries, git index and HEAD, and its lane log), with no process
of the account inside it and no live run holding it. It SHALL never remove a
source file or a branch, SHALL keep `*-base` clones and the train queue
(`trainq`, `trainq-*`), SHALL remove a linked cache as a link, and with
`--dry-run` SHALL drop nothing.

#### Scenario: only a quiet worktree loses its caches {#deployment/FR-1622/S1}
- **GIVEN** worktrees that are quiet, recently touched, with a process inside, held by a live run, with a recent lane log, a base clone and the train queue
- **WHEN** the sweep runs
- **THEN** only the quiet one loses `_build` and `deps`, its source stays, and each other is kept with its reason or by its name

#### Scenario: a dry run and a linked cache {#deployment/FR-1622/S2}
- **GIVEN** a quiet worktree whose `deps` links to a shared directory
- **WHEN** the sweep runs with `--dry-run` and then without
- **THEN** the dry run drops nothing, and the run removes the link and keeps its target

#### Scenario: the converge installs the timer {#deployment/FR-1622/S3}
- **GIVEN** a loop account with checkouts
- **WHEN** the `loop_host` role converges
- **THEN** the sweep's service runs over the lane, train and loop roots with 3 quiet hours, its timer runs every 30 minutes and is enabled; a host with no checkout gets no timer
