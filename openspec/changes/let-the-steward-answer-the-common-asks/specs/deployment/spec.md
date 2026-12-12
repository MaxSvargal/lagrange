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

### Requirement: `deployment/FR-9177` - a lane account records an answer through the loop command wrapper

The `loop_host` role SHALL give each account of `lagrange_loop_lane_answerers`
one sudoers line that runs the loop command wrapper of `deployment/FR-1521`
and nothing else, validated before it is written, and SHALL install the
wrapper and its settings, naming those accounts as `LANES`, when that list or
the loop operator is set; with an empty list it SHALL remove that sudoers
file. Called through sudo by a lane account, the wrapper SHALL run only
`status`, `inbox` and `answer`, as the loop owner in its checkout with the
owner's loop env and actor orchestrator, an answer recorded `--by
orchestrator`; any other verb, `repair` and a caller's own `--by` SHALL be
refused with exit 1 and nothing run. The route SHALL hold no key, password or
other secret in the repository: the loop owner reaches its database role by
peer authentication as before.

#### Scenario: a lane answers through the wrapper {#deployment/FR-9177/S1}
- **GIVEN** wrapper settings naming the lanes lane1 and lane3 and a stub `lagrange-as`
- **WHEN** lane1 runs the wrapper through sudo with `answer RUN go`, lane3 with `inbox`, lane1 with `decide`, `priority`, `repair` and `answer` with its own `--by`, and the operator with `priority`
- **THEN** the answer runs as the owner in its checkout with `--by orchestrator`, the inbox runs, each other lane command is refused with exit 1 and nothing runs, and the operator's priority runs

#### Scenario: the converge gives the route only to listed lanes {#deployment/FR-9177/S2}
- **GIVEN** the role's defaults, tasks and templates
- **WHEN** the role converges with lane answerers, and with none
- **THEN** each listed account's one sudoers line names the wrapper, written with mode 0440 after `visudo -cf`, the wrapper's settings name the lanes, and with none the sudoers file is removed
