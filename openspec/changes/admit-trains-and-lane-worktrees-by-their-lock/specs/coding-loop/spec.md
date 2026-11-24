## ADDED Requirements

### Requirement: `coding-loop/FR-832` - a lane, train or loop worktree is ready after it is made and after a merge that moves mix.lock

`mix gatehouse.lane.new`, the lander's merge and rebase steps, the train command of `coding-loop/FR-649` and the loop's worktree placement SHALL each run the worktree readiness check on the worktree they made or changed: after `mix gatehouse.lane.new` prepared it, after a lander or train merge or rebase whose applied range changed `mix.lock`, and after the loop placed it. The check SHALL run `mix deps.loadpaths --no-compile`; when that fails it SHALL run `mix deps.get` once and check again, and SHALL refuse, naming the cause, only when the second check fails. A merge or rebase that leaves `mix.lock` unchanged SHALL run no check. `mix gatehouse.lane.new --no-ready` and `ready: false` of the loop's placement SHALL skip it.

#### Scenario: a merge that raises a dependency fetches it {#coding-loop/FR-832/S1}
- **GIVEN** a worktree whose `deps/` match its lock, and a branch whose `mix.lock` differs in one row
- **WHEN** the lander merges the branch
- **THEN** `mix deps.get` runs once in the worktree, the second `deps.loadpaths` passes, and the landing goes on

#### Scenario: a merge that leaves the lock alone runs no check {#coding-loop/FR-832/S2}
- **GIVEN** a branch whose range does not touch `mix.lock`
- **WHEN** the lander merges it
- **THEN** the command seam records no `mix` call for readiness

#### Scenario: a failed fetch is refused with its cause {#coding-loop/FR-832/S3}
- **GIVEN** a worktree whose lock moved and a `mix deps.get` that exits 1 with the line `Failed to fetch ash`
- **WHEN** the check runs after the merge
- **THEN** the step is refused with `dependencies do not match mix.lock after one mix deps.get` and the tail of the fetch's output, and the entry stays queued

#### Scenario: a new lane whose lock differs from its checkout's is made ready {#coding-loop/FR-832/S4}
- **GIVEN** a checkout whose `mix.lock` differs from the base's `mix.lock`
- **WHEN** `mix gatehouse.lane.new NAME` runs, and again with `--no-ready`
- **THEN** the first run fetches once and ends ready, and the second runs no readiness call

### Requirement: `coding-loop/FR-833` - one readiness check serves a gate run, a lane, a train and the command line

The lock and build part of the readiness check SHALL be one function of `gatehouse_openspec`, and `Lagrange.Loop.Ready.check/2` SHALL call it after its disk check, so the scenarios of `coding-loop/FR-691` hold unchanged. `mix gatehouse.worktree.ready [DIR]` SHALL run it on DIR (default the current worktree), print `ready` or each finding, and exit 0 or 1.

#### Scenario: the command names a mismatch and fetches it {#coding-loop/FR-833/S1}
- **GIVEN** a worktree whose `deps/ash` is older than its lock
- **WHEN** `mix gatehouse.worktree.ready DIR` runs
- **THEN** it fetches once, prints `ready` and exits 0

#### Scenario: the command refuses a dangling build link {#coding-loop/FR-833/S2}
- **GIVEN** a worktree whose `_build/test/lib/x` links into a missing `deps/x`
- **WHEN** the command runs
- **THEN** it exits 1 naming `x` and `mix gatehouse.worktree.warm`

#### Scenario: the gate run's check is the same function {#coding-loop/FR-833/S3}
- **GIVEN** a source test that reads `packages/lagrange_loop/lib/lagrange/loop/ready.ex`
- **WHEN** it looks for `deps.loadpaths` and `deps.get` there
- **THEN** it finds neither, and `coding-loop/FR-691/S1` and `S2` still pass
