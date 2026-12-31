## ADDED Requirements

### Requirement: `testing/FR-12283` - the lane prune ends within its budget and keeps a lane only for work

`mix gatehouse.lanes.prune` SHALL judge, act on and report one linked worktree before it judges the next, and SHALL
list the first-parent history of the base and the branches it holds once for all of them. Under
`GATEHOUSE_PRUNE_BUDGET_SECONDS` it SHALL start no worktree after that time, always doing at least one, name how many
are left, exit 0 and, unless dry, keep its place in the git directory so the next run begins after it. The seat's daily
run SHALL share that budget (default 2700) among the repositories still to run and SHALL print each repository's lines
as they are written. Untracked `_build`, `deps` and `node_modules` SHALL NOT count as uncommitted work. A file of
another account SHALL keep a worktree only where this account may not write its directory: such directories under
ignored or untracked build output SHALL be emptied as their owner through `lagrange-as`, and one anywhere else SHALL
keep the worktree whole.

#### Scenario: a spent budget leaves the rest for the next run {#testing/FR-12283/S1}
- **GIVEN** an unlanded and two landed lanes and a spent budget
- **WHEN** the prune runs three times
- **THEN** the first names two left and keeps its place, and each later run takes the next lane

#### Scenario: each lane is judged after the one before it is reported {#testing/FR-12283/S2}
- **GIVEN** two landed lanes, the second made unclean when the first is reported
- **WHEN** the prune runs
- **THEN** the first is removed and the second kept as unclean

#### Scenario: one listing serves every lane {#testing/FR-12283/S3}
- **GIVEN** three landed lanes
- **WHEN** the prune runs
- **THEN** git lists the first-parent history and the merged branches once each and no `merge-base` is asked

#### Scenario: untracked build output is not work {#testing/FR-12283/S4}
- **GIVEN** two landed lanes with untracked `_build` in a package, one also with a new source file
- **WHEN** the prune runs
- **THEN** the first is removed, and the second is kept naming the source file only, its build output in place

#### Scenario: another account's files in writable directories keep nothing {#testing/FR-12283/S5}
- **GIVEN** a landed lane whose files another account owns, in directories this account may write
- **WHEN** the prune runs
- **THEN** it is removed and `lagrange-as` is not called

#### Scenario: a sealed tracked directory keeps the lane whole {#testing/FR-12283/S6}
- **GIVEN** a landed lane with a tracked and an ignored directory this account may not write
- **WHEN** the prune runs
- **THEN** it is kept naming the tracked one, and the ignored files are still there

#### Scenario: the repositories share the budget {#testing/FR-12283/S7}
- **GIVEN** two registered repositories with lanes and a budget of 1000 s
- **WHEN** the seat prune runs
- **THEN** the first gets at most 500 s and the second what is left

#### Scenario: a repository prints as it runs {#testing/FR-12283/S8}
- **GIVEN** a registered repository whose prune exits 3
- **WHEN** the seat prune runs
- **THEN** its lines reach standard output with its budget, and the exit code is named

#### Scenario: the budget of the environment bounds a run {#testing/FR-12283/S9}
- **GIVEN** two landed lanes, a slow git and `GATEHOUSE_PRUNE_BUDGET_SECONDS=1`
- **WHEN** the task runs
- **THEN** one lane is removed, one is named as left and the task succeeds
