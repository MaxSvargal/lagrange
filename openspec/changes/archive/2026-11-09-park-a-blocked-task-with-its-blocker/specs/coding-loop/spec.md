## ADDED Requirements

### Requirement: `coding-loop/FR-234` - a blocked task parks with its blocker

The coder's closing note SHALL take an optional string `blocked`, and the
coder's system prompt SHALL tell it to set `blocked` to the blocker when the
task cannot be done in this checkout. When a partial note sets a non-blank
`blocked`, the runner SHALL keep the run's diff, park the task with the ask
`blocked: task ID: TEXT`, record the overflow event with outcome `blocked`,
and SHALL NOT commit a stable part or add a subtask. A stable part SHALL NOT
consist only of the change's own `tasks.md`, and its subtask SHALL be added
directly under its task's current line. The store's atom attributes SHALL
name their closed sets so every stored value loads.

#### Scenario: a blocked note parks the task {#coding-loop/FR-234/S1}
- **GIVEN** a partial note with `blocked: "change x has not landed"` and no `rest_tokens`
- **WHEN** the task overflows
- **THEN** the run is parked with ask `blocked: task 1.1: change x has not landed`, the event outcome is `blocked`, and no stable-part commit exists

#### Scenario: progress text is no stable part {#coding-loop/FR-234/S2}
- **GIVEN** a partial note whose `stable_files` is only the change's `tasks.md`
- **WHEN** the task overflows
- **THEN** no subtask is added and no stable-part commit is made

#### Scenario: the subtask lands under its task {#coding-loop/FR-234/S3}
- **GIVEN** an earlier task of the run lengthened `tasks.md`
- **WHEN** a later task commits a stable part
- **THEN** its subtask line follows that task's own line

#### Scenario: stored atoms load {#coding-loop/FR-234/S4}
- **GIVEN** a run stored with radius `coupled` and a loop with outcome `waiting`
- **WHEN** they are read through Ash
- **THEN** they load as atoms, and every atom attribute of the store names its closed set

#### Scenario: the engine's stored atoms name their sets {#coding-loop/FR-234/S5}
- **GIVEN** the experiment's `stop_code` and a host consumption row's `unit`
- **WHEN** their attribute constraints are read
- **THEN** each lists its closed set of values
