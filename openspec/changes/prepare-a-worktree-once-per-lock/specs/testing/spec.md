## MODIFIED Requirements

### Requirement: `testing/FR-1003` — a session prepares the checkout it opens in

The `gatehouse-openspec` plugin's `SessionStart` hook SHALL find the
checkout from the hook input's `cwd` and run `mix deps.get`, `mix compile`
and `mix gatehouse.githooks` there. It SHALL compile with `MIX_ENV=test`,
the env `mix precommit` runs in, and run no compile in another env. When
all three pass, it SHALL write a stamp under `_build/` holding the hash of
`mix.lock` and that env; a later session whose stamp matches and whose
`deps/` exists SHALL run only `mix gatehouse.githooks`. When a step fails,
the session SHALL start and the hook's context SHALL name the checkout and
the failed step. The hook SHALL stop waiting after 240 seconds, leave the
remaining steps running in the background, writing their output to a log
under `_build/` and the stamp when they pass, and its context SHALL name
the checkout, the step still running and the log. The hook SHALL be
declared with a five-minute timeout, past which the session starts without
it.

#### Scenario: a fresh linked worktree {#testing/FR-1003/S1}
- **WHEN** a session opens in a linked worktree with an empty `deps/` while `$CLAUDE_PROJECT_DIR` names the main checkout
- **THEN** the worktree's `deps/` holds the lock's deps and the main checkout is unchanged

#### Scenario: no network {#testing/FR-1003/S2}
- **WHEN** `mix deps.get` fails
- **THEN** the session starts and the context names the checkout and `mix deps.get`

#### Scenario: a slow preparation does not hold the session {#testing/FR-1003/S4}
- **GIVEN** a `mix compile` that runs for longer than the hook's 240-second wait
- **WHEN** a session opens
- **THEN** the hook ends within the wait, its context names the checkout, `mix compile` and the log, and the stamp appears once the background steps pass

#### Scenario: a prepared checkout is not prepared again {#testing/FR-1003/S5}
- **GIVEN** a stamp holding the hash of the checkout's `mix.lock` and `test`, and a `deps/` directory
- **WHEN** a session opens
- **THEN** `mix gatehouse.githooks` is the only `mix` command the hook runs

#### Scenario: a changed lock prepares again {#testing/FR-1003/S6}
- **GIVEN** a stamp holding the hash of an earlier `mix.lock`
- **WHEN** a session opens
- **THEN** `mix deps.get` and `mix compile` run, and the stamp holds the hash of the current `mix.lock`

#### Scenario: the hook compiles in the gates' env {#testing/FR-1003/S7}
- **WHEN** the hook runs `mix compile` with no `MIX_ENV` in its environment
- **THEN** `mix compile` runs with `MIX_ENV=test`, and no `mix` command runs with another env

## ADDED Requirements

### Requirement: `testing/FR-1045` - a package suite in a linked worktree starts from the lock

Before Lagrange's gates run any package's suite in a linked worktree, the
lane preparation SHALL bring the worktree's `deps/` to its `mix.lock`: it
SHALL clone, copy-on-write where the disk allows, each dependency
directory the worktree lacks from the main checkout, then run
`mix deps.get` in the worktree, which fetches what is missing and replaces
what does not match the lock. It SHALL write and honour the stamp of
`testing/FR-1003`, so a worktree whose stamp matches its `mix.lock` runs
no `mix deps.get`. A failed `mix deps.get` SHALL fail the lane and name
the worktree and the dependency `mix` reported.

#### Scenario: the hosting suite in a fresh worktree {#testing/FR-1045/S1}
- **GIVEN** a linked worktree with an empty `deps/` whose main checkout holds `elixir_make`
- **WHEN** the gates run the `lagrange_hosting` lane
- **THEN** `muontrap` compiles and the lane's suite runs, and the output holds no `the dependency is not available`

#### Scenario: deps cloned before a dependency bump {#testing/FR-1045/S2}
- **GIVEN** a linked worktree whose `deps/oban` holds a version older than the one its `mix.lock` names
- **WHEN** the gates run any package lane
- **THEN** `deps/oban` holds the version the lock names before the lane's suite starts

#### Scenario: a matching stamp fetches nothing {#testing/FR-1045/S3}
- **GIVEN** a linked worktree whose stamp holds the hash of its `mix.lock`
- **WHEN** the gates run a package lane
- **THEN** no `mix deps.get` runs

### Requirement: `testing/FR-1109` - one command makes a prepared lane worktree

`mix gatehouse.lane.new NAME [--base REF] [--dir PATH]` SHALL run `git
worktree add -b lane/NAME DIR BASE` (BASE defaults to `origin/main`, DIR to
`<repo>-wt/NAME` beside the main checkout), clone the invoking checkout's
`deps/` and `_build/` into DIR, copy-on-write where the OS allows, run the
once-per-lock preparation of `testing/FR-1003` there, which installs the
githooks, and print DIR. It SHALL refuse, before changing anything, a name
whose branch or directory exists. A failed preparation SHALL keep the
worktree and name it and the failed step.

#### Scenario: a new lane worktree {#testing/FR-1109/S1}
- **WHEN** `mix gatehouse.lane.new one` runs in a checkout holding `deps/` and `_build/`
- **THEN** `lane/one` is checked out at the printed directory, which holds the checkout's `deps/` and `_build/` and the stamp of `testing/FR-1003`, and the preparation ran `mix deps.get` and `mix gatehouse.githooks` there

#### Scenario: an existing branch or directory {#testing/FR-1109/S2}
- **WHEN** the branch `lane/one` or the directory already exists
- **THEN** the command fails naming which, and no branch or directory is created

#### Scenario: a failed preparation {#testing/FR-1109/S3}
- **WHEN** `mix deps.get` fails in the new worktree
- **THEN** the command fails naming the directory and `mix deps.get`, and the worktree remains
