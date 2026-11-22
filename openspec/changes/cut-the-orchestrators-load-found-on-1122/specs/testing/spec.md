## ADDED Requirements

### Requirement: `testing/FR-1488` - an agent's heavy test command runs through the heavy queue, one run per tree and command

Under `GATEHOUSE_ACTOR` `agent` or `runner`, a `mix test` command whose
arguments match an entry of the repository's `heavy:` list (by default the
tags `local_play` and `molecule`) SHALL be run through `mix gatehouse.heavy
enqueue` (`testing/FR-1239`) by the agent hook, not started directly. The
queue SHALL key a run by the worktree's tree and the command's argv; an
enqueue whose key matches a queued or running run SHALL wait on that run's id
and exit with its code, and SHALL NOT start a second run. A command no
`heavy:` entry matches SHALL run as today.

#### Scenario: a duplicate joins the running one {#testing/FR-1488/S1}
- **GIVEN** an agent's `mix test --only local_play` running through the queue in a worktree
- **WHEN** a second agent command with the same argv starts in the same worktree on the same tree
- **THEN** no second run starts, the second command waits on the first run's id, and it exits with that run's code

#### Scenario: a heavy command started directly is routed {#testing/FR-1488/S2}
- **GIVEN** `GATEHOUSE_ACTOR=agent` and a repository whose `heavy:` list names `local_play`
- **WHEN** the agent runs `mix test --only local_play` in Bash
- **THEN** the hook runs it as `mix gatehouse.heavy enqueue -- mix test --only local_play` and waits on its id

#### Scenario: a light command is untouched {#testing/FR-1488/S3}
- **GIVEN** the same setting
- **WHEN** the agent runs `mix test test/one_test.exs`
- **THEN** it runs directly as today

### Requirement: `testing/FR-1489` - the pre-push hook finds a built dependency directory in a fresh worktree

When the pre-push hook runs in a worktree with no built `deps/` and no
`MIX_DEPS_PATH`, it SHALL use the `deps/` of the main worktree of the same
git common directory when that holds a build for the same `mix.lock`, else
the warm seed of `deployment/FR-548` for that lock, and SHALL print which it
used. Only when neither exists SHALL it fail, naming both paths it tried.

#### Scenario: a fresh worktree pushes {#testing/FR-1489/S1}
- **GIVEN** a fresh worktree with no `deps/` whose main worktree holds a built `deps/` for the same `mix.lock`
- **WHEN** the pre-push hook runs
- **THEN** it runs its checks with that `deps/`, prints the path, and does not fail for missing dependencies

#### Scenario: nothing built, a named failure {#testing/FR-1489/S2}
- **GIVEN** a fresh worktree whose main worktree has no `deps/` and no warm seed for its lock
- **WHEN** the pre-push hook runs
- **THEN** it exits non-zero naming both paths it tried
