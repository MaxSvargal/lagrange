## ADDED Requirements

### Requirement: `testing/FR-1013` — every declared screen action is tested without a hand-written test

The derived surface suites SHALL have a `:screen` kind. For each declared
screen and each action it declares, the suite SHALL derive a check that
finds the control by `data-action`, runs it as an actor the policy allows
and asserts the action ran, and asserts that the control is absent for an
actor the policy refuses. Each check SHALL be keyed
`surface:screen:<key>/<action>`. Removing an action's control from the
drawn page SHALL fail its check.

#### Scenario: a declared action is found, runs and hides {#testing/FR-1013/S1}
- **GIVEN** a screen declaring `archive` and the `:screen` kind registered
- **WHEN** the suite runs
- **THEN** a check keyed `surface:screen:<key>/archive` passes for an allowed actor and finds no control for a refused one
