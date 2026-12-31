## ADDED Requirements

### Requirement: `coding-loop/FR-12492` - the guards of a task run in one call

The task gate SHALL run `readonly`, `test_integrity` and `task_ledger` with one command, so a task waits for one seat, and SHALL judge each by its own row. A guard without a row SHALL count as not run, never as passed. `task_ledger` SHALL run by its name in a project whose gates list no such step.

#### Scenario: one run judges every guard {#coding-loop/FR-12492/S1}
- **GIVEN** a finished task
- **WHEN** its gate runs the guards
- **THEN** one command ran and each guard has its verdict

#### Scenario: a guard the run did not reach {#coding-loop/FR-12492/S2}
- **GIVEN** a run that stops before its last guard
- **WHEN** the gate reads it
- **THEN** the guards before it are judged and the last one counts as not run

#### Scenario: a project lists no ledger step {#coding-loop/FR-12492/S3}
- **GIVEN** a project whose gates do not list `task_ledger`
- **WHEN** the step runs by its name
- **THEN** it judges the ticks of the project

### Requirement: `coding-loop/FR-12493` - the steward leaves a branch a recent batch holds

The steward SHALL NOT land a finished lane whose commit another lane branch of the mirror holds, when that branch is younger than the hours a claim lapses in and has no report of its own. Once that branch is older it SHALL offer the lane again. A lane that another reported lane is stacked on SHALL land on its own.

#### Scenario: a recent batch branch holds the lane {#coding-loop/FR-12493/S1}
- **GIVEN** a finished lane whose commit a recent branch without a report holds
- **WHEN** the steward looks for lanes to land
- **THEN** it leaves the lane, and lands it once that branch is old

#### Scenario: another reported lane is stacked on it {#coding-loop/FR-12493/S2}
- **GIVEN** a finished lane whose commit another lane with a report holds
- **WHEN** the steward looks for lanes to land
- **THEN** it lands the lane
