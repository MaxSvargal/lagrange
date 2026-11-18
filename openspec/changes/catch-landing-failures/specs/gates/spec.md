## ADDED Requirements

### Requirement: `testing/FR-1360` - a pass recorded in one worktree counts in the others of its repository

`mix gatehouse.passed <gate> <commit>` SHALL accept a row for `commit`
found in `_build/<gate>.passed` of any worktree that `git worktree list`
names for this repository, when that row's tree equals the local tree of
`commit` and the local checkout has no tracked change, and SHALL name the
worktree the row came from. A row whose tree differs SHALL NOT count.

#### Scenario: a lane's pass lets the main checkout push {#testing/FR-1360/S1}
- **GIVEN** a clean main checkout at commit C with no row for C, and a lane worktree of the same repository whose record holds `prepush`, C and C's tree
- **WHEN** `mix gatehouse.passed prepush C` runs in the main checkout
- **THEN** it exits 0 naming the lane worktree

#### Scenario: a sibling row of another tree {#testing/FR-1360/S2}
- **GIVEN** the lane's row for C carries a tree other than C's
- **WHEN** `mix gatehouse.passed prepush C` runs in the main checkout
- **THEN** it exits 1 with the refusal of `testing/FR-1111`
