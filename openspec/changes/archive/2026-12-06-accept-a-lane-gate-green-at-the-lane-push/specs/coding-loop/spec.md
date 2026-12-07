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
