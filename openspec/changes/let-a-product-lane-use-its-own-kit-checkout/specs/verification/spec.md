## ADDED Requirements

### Requirement: `verification/FR-1300` - a checkout names its own kit checkout

A file named `lagrange-path` in a checkout's own git directory (`git
rev-parse --git-dir`, one per worktree) SHALL name the kit checkout for
that checkout, as one absolute path on its first line. Each hook of the
`gatehouse-openspec` plugin that runs `mix` in a checkout SHALL run it
with `LAGRANGE_PATH` set from that checkout's file when the file names an
existing directory, else with the `LAGRANGE_PATH` it inherited, and the
`SessionStart` hook SHALL export the session checkout's value to the
session. A file naming no existing directory SHALL be ignored, and the
hook's context SHALL name the file and the path. `mix gatehouse.lane.new
--kit PATH` SHALL write the new worktree's file with `PATH` made absolute,
and SHALL refuse, creating nothing, a `PATH` that is not a directory.

#### Scenario: each checkout's gate runs with its own kit {#verification/FR-1300/S1}
- **GIVEN** a session whose environment sets `LAGRANGE_PATH=/kit/a`, gated fixture worktrees W and V of one repository, W's git directory holding `lagrange-path` with `/kit/b` (an existing directory) and V's holding none, and a `mix` stub that records `LAGRANGE_PATH`
- **WHEN** the commit hook grades `git -C W commit -m x` and then `git -C V commit -m x`
- **THEN** the stub recorded `/kit/b` for W and `/kit/a` for V

#### Scenario: the session gets the worktree's kit {#verification/FR-1300/S2}
- **GIVEN** W of S1 and a `CLAUDE_ENV_FILE`
- **WHEN** a session opens in W
- **THEN** the env file exports `LAGRANGE_PATH=/kit/b`, and the preparation steps recorded `/kit/b`

#### Scenario: a stale file is ignored and named {#verification/FR-1300/S3}
- **GIVEN** W's file naming a directory that does not exist
- **WHEN** a session opens in W
- **THEN** the steps run with the inherited `LAGRANGE_PATH`, nothing is exported for it, and the context names the file and the missing path

#### Scenario: a lane is created on a kit checkout {#verification/FR-1300/S4}
- **WHEN** `mix gatehouse.lane.new x --kit ../kit` runs from a fixture checkout beside an existing `../kit`
- **THEN** the new worktree's git directory holds `lagrange-path` with the absolute path of `../kit`, its main checkout's git directory holds no such file, and `git status` in the worktree is clean

#### Scenario: a missing kit refuses the lane {#verification/FR-1300/S5}
- **WHEN** `mix gatehouse.lane.new x --kit /no/such/dir` runs
- **THEN** it exits non-zero naming `/no/such/dir`, and no branch or directory was created

## MODIFIED Requirements

### Requirement: `verification/FR-1050` - the commit hook grades the repository the commit names

The plugin's `PreToolUse` hook on `Bash` SHALL find, for each `git`
invocation in the command whose subcommand is `commit`, the directory
that invocation commits in: its `-C` options applied in order, each
relative to the one before, as git applies them, starting from the
directory the last `cd DIR` earlier in the command moved to, else from
the tool input's `cwd`. A `-C` or `cd` path naming `$NAME` or `${NAME}`
SHALL be expanded from an assignment `NAME=value` (or `export
NAME=value`) earlier in the command, else from `HOME`. A commit whose
directory still holds `$`, `$(` or a backquote after that SHALL be
refused, the refusal naming the unexpanded path and `git -C <absolute
path> commit` as the form to use. It SHALL grade each other directory's
nearest checkout holding a `.gatehouse.exs`, and SHALL pass a commit whose
directory has none, whatever the session's `cwd` holds. A command naming
no `git commit` SHALL pass without grading.

#### Scenario: a commit into another checkout {#verification/FR-1050/S1}
- **GIVEN** a session whose `cwd` is a directory with no `.gatehouse.exs`, and a gated fixture checkout W whose gate fails
- **WHEN** the hook receives `git -C W commit -m x`
- **THEN** it blocks with W's gate report

#### Scenario: the session's checkout is not graded for another's commit {#verification/FR-1050/S2}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and an ungated directory U
- **WHEN** the hook receives `git -C U commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: chained -C options {#verification/FR-1050/S3}
- **GIVEN** a gated fixture checkout at `R/w` whose gate fails
- **WHEN** the hook receives `git -C R -C w commit -m x`
- **THEN** it blocks with the gate report of `R/w`

#### Scenario: a cd earlier in the command moves the commit {#verification/FR-1050/S4}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate fails, and a gated checkout K whose gate passes
- **WHEN** the hook receives `cd K && git commit -m x`
- **THEN** it passes, and A's gate did not run

#### Scenario: a variable assigned in the command is expanded {#verification/FR-1050/S5}
- **GIVEN** the checkouts of S4
- **WHEN** the hook receives `W=K; git -C "$W" commit -m x`, and then `git -C "${W}" commit -m x` with `W=K` exported earlier in the same command
- **THEN** both pass, and A's gate did not run

#### Scenario: a path the hook cannot expand is refused {#verification/FR-1050/S6}
- **GIVEN** a session whose `cwd` is gated checkout A whose gate passes
- **WHEN** the hook receives `git -C "$UNSET_DIR" commit -m x`, and then `git -C "$(pwd)" commit -m x`
- **THEN** it blocks both, each refusal naming the unexpanded path and `git -C <absolute path> commit`, and A's gate did not run
