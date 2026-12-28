## ADDED Requirements

### Requirement: `coding-loop/FR-510` - gc frees a loop none of whose runs is parked

`mix lagrange.loop gc` SHALL count a loop as parked only while one of its
task runs is `waiting` or `stalled`. A loop whose recorded outcome is
`waiting` or `stalled` and none of whose task runs is SHALL be treated as
an ended loop: its worktree SHALL be removed when it has no uncommitted
changes and kept and named when it has, and its branches SHALL be
offered for deletion. Before gc deletes an ended loop's `loop/` or `plan/`
branch whose head the base does not hold, it SHALL write that head to
`refs/loop-attic/<branch>` and SHALL print the branch, the number of its
commits the base lacks and the attic ref. When that ref already holds a
commit the head is not part of, gc SHALL leave it and SHALL write the head
to `refs/loop-attic/<branch>-<first 8 of the head>`. gc SHALL NOT delete a
branch whose attic write failed.

#### Scenario: a waiting loop whose runs all converged {#coding-loop/FR-510/S1}
- **GIVEN** a loop with outcome `waiting`, every task run of it `converged`, a clean worktree and a branch the base holds
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch are gone and gc does not list the loop as parked

#### Scenario: unlanded commits are kept {#coding-loop/FR-510/S2}
- **GIVEN** the loop of S1 whose branch holds 3 commits the base lacks
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch is gone, `refs/loop-attic/<branch>` points at its old head, and the output names the branch, `3 commits` and the ref

#### Scenario: a waiting loop with a waiting run {#coding-loop/FR-510/S3}
- **GIVEN** a loop with outcome `waiting` and one task run `waiting`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branches remain and gc lists the loop as parked

#### Scenario: the branch grew after an earlier copy {#coding-loop/FR-510/S4}
- **GIVEN** the loop of S2 whose `refs/loop-attic/<branch>` holds an older commit of the branch
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch is gone, that ref still holds the older commit, `refs/loop-attic/<branch>-<first 8 of the head>` holds the head, and gc exits 0

### Requirement: `coding-loop/FR-511` - gc reports what it did, not what it planned

`mix lagrange.loop gc` SHALL NOT offer to delete a branch that is checked
out in a worktree it keeps; it SHALL list such a branch as `kept branch
B: checked out at PATH`. After it runs a removal, gc SHALL print
`removed` for a worktree or a branch only when it is gone, and for each
removal that did not happen SHALL print `could not remove X: REASON`,
REASON being git's first line, SHALL go on with the rest, and SHALL exit
non-zero. `--dry-run` SHALL print the same plan with `would remove` and
change nothing.

#### Scenario: a branch checked out in a kept worktree {#coding-loop/FR-511/S1}
- **GIVEN** a `loop/` branch the base holds, checked out in a worktree gc keeps as parked
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch remains, the output reads `kept branch` with the worktree's path, no line says `removed branch` for it, and gc exits 0

#### Scenario: a removal git refuses {#coding-loop/FR-511/S2}
- **GIVEN** two ended loops' branches, one of which git refuses to delete
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the other branch is gone and printed as removed, the refused one is printed as `could not remove` with git's reason, and gc exits non-zero
