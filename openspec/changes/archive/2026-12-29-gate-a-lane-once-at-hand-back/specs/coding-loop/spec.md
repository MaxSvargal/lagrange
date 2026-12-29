## ADDED Requirements

### Requirement: `coding-loop/FR-2145` - a task commit of the runner runs no full gate

The runner SHALL commit a task on a lane branch so that the commit runs only the guards (`testing/FR-2064`) and no full precommit, and SHALL take as the task's check the task's own Verify tests, run on the task commit, plus the guards. A red Verify SHALL go back to the coder as a repair, as a red gate does today.

#### Scenario: a task commit starts no full gate {#coding-loop/FR-2145/S1}
- **GIVEN** a run with a task whose Verify tests pass
- **WHEN** the runner commits the task
- **THEN** no `mix gatehouse.run precommit` ran for that commit and the task is ticked

#### Scenario: a red Verify is repaired {#coding-loop/FR-2145/S2}
- **GIVEN** a task whose Verify tests fail on its commit
- **WHEN** the runner checks the task
- **THEN** the coder gets a repair turn carrying the failing output

### Requirement: `coding-loop/FR-2146` - one full precommit at the end of a run or batch

At the end of a run, or of a batch of `batch_tasks` tasks, the runner SHALL run one full precommit on the branch head, send every finding to the coder in one fix turn, and run the gate again until it is green or the `repairs`, `finish_repairs` and park limits stop it, as the finish gate does today.

#### Scenario: one gate at the end {#coding-loop/FR-2146/S1}
- **GIVEN** a run of three tasks, each committed with a green Verify
- **WHEN** the run ends
- **THEN** one full precommit ran on the head

#### Scenario: all findings in one turn {#coding-loop/FR-2146/S2}
- **GIVEN** the end gate of S1 red with findings in two steps
- **WHEN** the runner sends them
- **THEN** one fix turn holds the findings of both steps, and the gate runs again on its commit

### Requirement: `coding-loop/FR-2147` - landing still needs a green head verdict

A landing SHALL still require a recorded green precommit verdict on the branch head; a run whose end gate is not green SHALL NOT be handed to the land queue.

#### Scenario: no green head, no hand-off {#coding-loop/FR-2147/S1}
- **GIVEN** a run whose end gate stayed red at the repair limit
- **WHEN** the runner ends it
- **THEN** it parks and queues nothing for landing
