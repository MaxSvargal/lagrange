## ADDED Requirements

### Requirement: `testing/FR-12210` — every state change of an application is raced, guarded or not

A suite that uses the transitions kit on an application SHALL derive one race for each update action that writes the state of a state machine in that application, whether or not `RequireState` guards the action. Each race SHALL expect one caller to succeed and every other to be refused because the row had already moved. Any other error SHALL fail the race, naming the resource, the action and the error.

#### Scenario: a state change with no guard fails its race {#testing/FR-12210/S1}
- **GIVEN** an application with a state machine whose action writes the state, holds no `RequireState` and does not run atomically
- **WHEN** a suite uses the transitions kit on the application
- **THEN** the suite holds a race for that action, and it fails naming the resource, the action and the eight callers that succeeded

#### Scenario: a new state change is raced with no edit of the test {#testing/FR-12210/S2}
- **GIVEN** a suite that uses the transitions kit on an application
- **WHEN** a resource of the application gains a guarded action that writes the state
- **THEN** the suite holds a race for the new action and the test file is unchanged

#### Scenario: a broken input is not a refusal {#testing/FR-12210/S3}
- **GIVEN** a race whose callers all fail on an invalid argument
- **WHEN** it runs
- **THEN** it fails and names the argument's error

### Requirement: `testing/FR-12201` — a state change is raced or left out with a reason

An update action that a transition declares and the transitions kit does not race SHALL be left out by its resource, its name and a reason; one with no race and no reason SHALL fail the suite, naming the resource and the action. An entry that names an action the application does not declare a transition for SHALL fail the suite.

#### Scenario: an action the kit cannot race needs a reason {#testing/FR-12201/S1}
- **GIVEN** an action whose target state is an argument, so the kit sees no state it writes
- **WHEN** the suite runs with no entry for it, then with an entry and a reason
- **THEN** the first fails naming the resource and the action, and the second passes

#### Scenario: an entry for a removed action fails {#testing/FR-12201/S2}
- **GIVEN** an entry that leaves out an action
- **WHEN** the resource no longer declares that action
- **THEN** the suite fails and names the entry
