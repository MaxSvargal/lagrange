## ADDED Requirements

### Requirement: `coding-loop/FR-1606` - the runner merges the base as a published ref before it resumes a coder

When a run waits on a stale base or a base conflict and its answer asks for the base, the runner SHALL merge the product's base itself as `origin/NAME` or `server/NAME`, and the item and the text it hands the coder SHALL name that ref and never a bare sha.

#### Scenario: a stale base is merged by the runner {#coding-loop/FR-1606/S1}
- **GIVEN** a parked run whose base `main` moved and whose answer says to bring the base in
- **WHEN** the runner resumes the run
- **THEN** the branch holds a merge of `origin/main` made by the runner, and the coder's text names `origin/main` and no sha

#### Scenario: a conflict names the ref {#coding-loop/FR-1606/S2}
- **GIVEN** a base that conflicts with the branch
- **WHEN** the runner parks or resumes the run
- **THEN** the conflict item names `origin/main`

### Requirement: `coding-loop/FR-1607` - the merged base is the product's base and never a green ref

The ref the runner merges SHALL be built from the `base:` of the product's `.gatehouse.exs`. A request to merge `origin/green` for a product whose base is `main` SHALL be refused with a line that names the base, and the runner SHALL merge the base.

#### Scenario: a green request merges the base {#coding-loop/FR-1607/S1}
- **GIVEN** a product with `base: main` and an answer that says to merge `origin/green`
- **WHEN** the runner handles the answer
- **THEN** it prints a line naming `main` and merges `origin/main`
