## ADDED Requirements

### Requirement: `coding-loop/FR-12416` - a watch tick reads the history once for all its waits

A watch tick SHALL answer which of its open waits on a task are met by one walk of the history, however many waits there are. A review step that starts no review SHALL read the names of the changed files and build no patch.

#### Scenario: many waits, one walk {#coding-loop/FR-12416/S1}
- **GIVEN** three changes that each wait on a task
- **WHEN** the watch asks which tasks it can take
- **THEN** the history is walked once

#### Scenario: a met wait among them {#coding-loop/FR-12416/S2}
- **GIVEN** one of those waits names a task whose commit is on the base
- **WHEN** the watch asks which tasks it can take
- **THEN** that change is taken and the two others wait, each with its reason

#### Scenario: a review under a day old {#coding-loop/FR-12416/S3}
- **GIVEN** a landing after a review of the same day
- **WHEN** the watch steps the review
- **THEN** the step waits and no patch of the range is built

### Requirement: `coding-loop/FR-12417` - a run the runner withdrew itself is no failure on merits

A loop whose only failures are runs the runner withdrew because their task is done on `main`, or to start them again, SHALL be classed `transient`, SHALL start again under the limits of a transient failure, and SHALL open no item that asks for a request or a task edit.

#### Scenario: done on main {#coding-loop/FR-12417/S1}
- **GIVEN** a failed loop with one run withdrawn as done on `main`
- **WHEN** the watch reads its failures
- **THEN** the loop is transient, its change starts again, and no `merits` item is open

#### Scenario: withdrawn to be started again {#coding-loop/FR-12417/S2}
- **GIVEN** a failed loop with one run withdrawn since the account answers again
- **WHEN** the watch reads its failures
- **THEN** the loop is transient, its change starts again, and no `merits` item is open

#### Scenario: any other withdrawal {#coding-loop/FR-12417/S3}
- **GIVEN** a failed loop with one run settled because its task cannot be built as written
- **WHEN** the watch reads its failures
- **THEN** the loop is `merits`
