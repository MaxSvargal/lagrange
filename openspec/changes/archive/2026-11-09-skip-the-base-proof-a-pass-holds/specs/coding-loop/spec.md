## ADDED Requirements

### Requirement: `coding-loop/FR-239` - a base already proven skips the preflight finish gate

The preflight of `coding-loop/FR-021` SHALL NOT run the finish gate on the base, and SHALL print one line naming why, when the base commit is already proven: it is the commit `refs/remotes/origin/green` names in the loop checkout, or the finish gate's ledger records a pass at it. The preflight SHALL fetch nothing to decide this, and SHALL run the gate as before for any other base.

#### Scenario: a base equal to green skips the gate {#coding-loop/FR-239/S1}
- **GIVEN** a checkout whose `refs/remotes/origin/green` is the base commit
- **WHEN** the preflight runs
- **THEN** it returns no reasons, the finish gate is not called, and one line says the base is proven by green

#### Scenario: a recorded pass skips the gate {#coding-loop/FR-239/S2}
- **GIVEN** a checkout whose finish gate ledger records a pass at the base commit
- **WHEN** the preflight runs
- **THEN** it returns no reasons, the finish gate is not called, and one line says the base is proven by the ledger

#### Scenario: an unproven base runs the gate {#coding-loop/FR-239/S3}
- **GIVEN** a checkout with no `refs/remotes/origin/green` at the base and no recorded pass
- **WHEN** the preflight runs
- **THEN** the finish gate is called on the base
