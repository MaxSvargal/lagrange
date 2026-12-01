## ADDED Requirements

### Requirement: `testing/FR-1639` - a seat's green prepush keeps its test passes on the checkout that sent it

When a `prepush` a seat ran exits 0 on the tree this checkout holds, whether attached (`Gatehouse.HeavyRun.Remote.run/2`, `Gatehouse.HeavyRun.Remote.start/4`) or detached and settled (`Gatehouse.HeavyRun.Remote.settle/3`), the checkout SHALL record the key of every test file of that tree in its pass store, so its next selection of unpassed tests on a tree with the same keys holds none of them. A run that exits non-zero, a run on a tree this checkout does not hold, a `precommit` and a `step:NAME` run SHALL record no test pass.

#### Scenario: a green routed prepush leaves no unpassed test {#testing/FR-1639/S1}
- **GIVEN** a clean HEAD holding a test file with no recorded pass, and a seat that reports the HEAD's tree and exits 0
- **WHEN** the heavy queue runs `prepush` on the seat
- **THEN** the test file's key has a recorded pass in the checkout's store

#### Scenario: a red, moved or other-gate run records no test pass {#testing/FR-1639/S2}
- **GIVEN** the same checkout
- **WHEN** a seat exits 1 on its tree, a seat exits 0 on another tree, and a `precommit` and a `step:sobelow` run exit 0 on its tree
- **THEN** the test file's key has no recorded pass
