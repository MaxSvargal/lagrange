## ADDED Requirements

### Requirement: `coding-loop/FR-968` - a routed green precommit is recorded for the tree it proved

When `Gatehouse.HeavyRun.Remote` runs `precommit` attached on a seat for a clean HEAD, and the seat's end line names exit 0 and the tree of that HEAD, it SHALL record a `precommit` verdict `ok` for that tree in the worktree, naming the seat and the run id. A red, lost or other-tree end SHALL record nothing.

#### Scenario: a green seat run records the tree {#coding-loop/FR-968/S1}
- **GIVEN** a clean HEAD with tree T and a seat that ends `lane-gate: run R of REPO, gate precommit, tree T, exit 0`
- **WHEN** the routed precommit returns
- **THEN** `Gatehouse.Verdicts.fetch(root, T, "precommit")` has status `ok`, the seat's name and R

#### Scenario: another tree records nothing {#coding-loop/FR-968/S2}
- **GIVEN** the HEAD of S1 and a seat that ends `tree U, exit 0` with U not T
- **WHEN** the routed precommit returns
- **THEN** no precommit verdict is recorded for T

### Requirement: `coding-loop/FR-969` - the lane push takes a seat's green of HEAD's tree

When no local `precommit` verdict is recorded for HEAD's tree, `mix gatehouse.lane.push` SHALL ask each seat of the repository for its last precommit run of that tree. It SHALL push when one seat answers exit 0 for that tree, and name the seat and run in its block. It SHALL refuse with today's text and the answers when no seat answers so.

#### Scenario: a seat's green pushes {#coding-loop/FR-969/S1}
- **GIVEN** a lane branch with no local verdict and a seat whose status of tree T is `exit 0`
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it pushes `lane/NAME` and the block names the seat and the run

#### Scenario: a red or running seat run refuses {#coding-loop/FR-969/S2}
- **GIVEN** the branch of S1 and a seat whose status of tree T is `exit 1` or `running`
- **WHEN** `mix gatehouse.lane.push` runs
- **THEN** it pushes nothing and names the seat's answer
