## ADDED Requirements

### Requirement: `testing/FR-1554` - an agent sends a focused run without a build

`lagrange-lane-run REPO GATE` SHALL bundle the calling worktree's tree, its
staged, unstaged and untracked unignored files included, as a commit over
the newest base the mirror holds, and SHALL leave the worktree's index,
branch and refs as they were. It SHALL pipe that bundle to
`lagrange-lane-gate REPO GATE` on the seat set for the account, stream its
output and exit with its status. On exit 75 it SHALL ask again every 30 s
until its wait (`--wait S`, 0 by default) ends, and then exit 75. It SHALL
start no `mix`, `elixir` or `erl` and SHALL NOT run the gate on the calling
host. The loop role SHALL install it and write its settings.

#### Scenario: an uncommitted edit is tested {#testing/FR-1554/S1}
- **GIVEN** a worktree with one edited and one untracked file
- **WHEN** `lagrange-lane-run p test:packages/p/test/a_test.exs` runs with a stub `ssh`
- **THEN** the stub's bundle holds a tree with both files, and the index, branch and refs are unchanged

#### Scenario: a busy seat is waited on and never run here {#testing/FR-1554/S2}
- **GIVEN** a stub seat that answers 75 twice and then 0
- **WHEN** it runs with `--wait 120`
- **THEN** the seat is asked three times, the script exits 0, and no `mix` stub ran

#### Scenario: an expired wait is refused {#testing/FR-1554/S3}
- **GIVEN** a stub seat that always answers 75
- **WHEN** it runs with `--wait 0`
- **THEN** it exits 75 and no `mix` stub ran

#### Scenario: the gate's own red is its exit {#testing/FR-1554/S4}
- **GIVEN** a stub seat that answers 2
- **WHEN** it runs
- **THEN** it exits 2 after one ask
