## ADDED Requirements

### Requirement: `coding-loop/FR-512` - a loop command on an unmigrated database says how to migrate it

Every `mix lagrange.loop` command except `setup`, and every MCP tool of
`coding-loop/FR-009`, SHALL check before it acts that the loop database
holds every migration the code expects. When it does not, the command
SHALL print `run mix lagrange.loop setup` and name the first missing
migration, print no stack trace, change nothing, and exit non-zero. A
database that cannot be reached SHALL keep its own error. A local
`rehearse` keeps `coding-loop/FR-474`.

#### Scenario: a missing migration {#coding-loop/FR-512/S1}
- **GIVEN** a loop database missing the migration that adds `items.target`
- **WHEN** `mix lagrange.loop approve CHANGE` runs
- **THEN** it prints `run mix lagrange.loop setup` naming that migration, prints no stack trace, changes no row and exits non-zero

#### Scenario: setup is exempt {#coding-loop/FR-512/S2}
- **GIVEN** the same database
- **WHEN** `mix lagrange.loop setup` runs
- **THEN** it migrates the database and exits 0

#### Scenario: an MCP tool says the same {#coding-loop/FR-512/S3}
- **GIVEN** the same database and a chat connected to `mix lagrange.loop mcp`
- **WHEN** the chat calls the `approve` tool
- **THEN** the result is an error holding `run mix lagrange.loop setup`

### Requirement: `coding-loop/FR-513` - the MCP server writes only protocol frames to standard output

`mix lagrange.loop mcp` SHALL write to standard output nothing but MCP
protocol frames, the first byte being the first frame. Compile,
dependency and rebuild output of the start, including the rebuild check
of `muontrap`, SHALL go to standard error. A start whose build is
current SHALL print nothing before its first frame.

#### Scenario: a stale build {#coding-loop/FR-513/S1}
- **GIVEN** a checkout whose build is out of date
- **WHEN** `mix lagrange.loop mcp` starts and receives `initialize`
- **THEN** every line on standard output parses as a protocol frame, and the compile lines are on standard error

#### Scenario: a current build {#coding-loop/FR-513/S2}
- **GIVEN** a checkout whose build is current
- **WHEN** `mix lagrange.loop mcp` starts
- **THEN** standard output holds no byte before the reply to `initialize`, and no `==> muontrap` line appears on either stream

### Requirement: `coding-loop/FR-514` - a pool user's files stay removable by the loop's user

When a turn that runs as a pool user (`coding-loop/FR-240`) ends, the
loop SHALL run through `lagrange-as`, as that user, a repair of its
checkout that sets the group `lagrange_loop_group` and group read, write
and search on every path the turn owns. Removing a worktree that fails
with a permission error SHALL repeat the removal through `lagrange-as` as
the owner of the failing path, and SHALL leave no `.removed-*` directory.
A path the repair or the removal cannot change SHALL be named in `status`
with its owner.
A pool user's turn SHALL build into its own build root
(`MIX_BUILD_ROOT=_build/pool-<user>`), so `_build/<env>` of the
worktree stays the loop user's. When a gate the loop user runs in the
worktree fails with `not owner` or a permission error on a path under
`_build` or `deps` that another account owns, the loop SHALL remove that
path through `lagrange-as` as its owner and run the gate once more; the
second failure is the gate's verdict.

#### Scenario: a tool leaves a closed directory {#coding-loop/FR-514/S1}
- **GIVEN** a turn as `dev2` after which a directory in the worktree has mode 0755 and group `dev2`
- **WHEN** the turn ends
- **THEN** the directory has group `lagrange_loop_group` and group write, and `dev1` can delete it

#### Scenario: a killed turn is removed anyway {#coding-loop/FR-514/S2}
- **GIVEN** a worktree holding a path `dev1` cannot delete because its turn was killed before the repair
- **WHEN** the worktree is removed
- **THEN** the removal runs as the path's owner, the worktree is gone and no `.removed-*` directory exists

#### Scenario: a path that cannot be changed {#coding-loop/FR-514/S3}
- **GIVEN** a path the owner cannot change either
- **WHEN** the worktree is removed
- **THEN** `status` names the path and its owner, and the command exits non-zero

#### Scenario: a pool user's turn leaves the loop's build alone {#coding-loop/FR-514/S4}
- **GIVEN** a turn as `dev2` that runs `mix compile` in `dev1`'s worktree
- **WHEN** the turn ends
- **THEN** its output is under `_build/pool-dev2`, and no path under `_build/test` or `_build/dev` is owned by `dev2`

#### Scenario: a foreign build directory does not fail the gate {#coding-loop/FR-514/S5}
- **GIVEN** `_build/test/lib/ecto/ebin` owned by `dev2`, mode 2775, and a gate as `dev1` whose compile fails `could not touch ".../ebin": not owner`
- **WHEN** the loop runs the gate
- **THEN** it removes `_build/test/lib/ecto` through `lagrange-as` as `dev2`, runs the gate again, and the second run's result is the verdict

### Requirement: `coding-loop/FR-515` - a task commit takes the change's claim for its lane

`mix gatehouse.openspec.task_commit CHANGE TASK` SHALL, for an approved
CHANGE, take the claim of CHANGE for the branch checked out where it runs
(`coding-loop/FR-241`, `coding-loop/FR-391`) when none is held, and treat
a claim that branch already holds as taken. It SHALL refuse, naming the
holder and committing nothing, when another holds it, when `HEAD` names
no branch, or when the remote does not answer (`no claim taken: remote
did not answer`). A draft change SHALL take no claim.

#### Scenario: a lane made outside lane.new {#coding-loop/FR-515/S1}
- **GIVEN** a lane made by `git worktree add` and an approved CHANGE with no claim
- **WHEN** its first `task_commit CHANGE 1.1` runs
- **THEN** `refs/claims/CHANGE` names `lane/NAME` and the commit is made

#### Scenario: the loop already holds the change {#coding-loop/FR-515/S2}
- **GIVEN** a claim on CHANGE held by a loop on another host
- **WHEN** `task_commit CHANGE 1.1` runs in a lane
- **THEN** it refuses naming that holder and makes no commit

#### Scenario: a claim already held by the branch {#coding-loop/FR-515/S3}
- **GIVEN** a lane started with `lane.new --change CHANGE`
- **WHEN** `task_commit CHANGE 1.2` runs
- **THEN** the claim is unchanged and the commit is made

#### Scenario: a draft change {#coding-loop/FR-515/S4}
- **GIVEN** a change with status `draft`
- **WHEN** `task_commit CHANGE 1.1` runs
- **THEN** no claim is taken and the commit is made
