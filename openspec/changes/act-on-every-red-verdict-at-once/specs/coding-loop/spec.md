## ADDED Requirements

### Requirement: `coding-loop/FR-354` - every red verdict is classified

The host's reactor SHALL classify each `red` or `lost` row of the verdict
stream (`deployment/FR-359`) within one minute of the row, and append a
`classified` row naming the class and its evidence. The class SHALL be `env`
when the run's preflight refused or a step exited for a missing input; `load`
when every failed step failed by a timeout, the host load at the end exceeded
the host's heavy-run turns, and the run is the first for that commit and
gate; `lost` for a `lost` row; and `code` in every other case, a second red
of the same commit and gate included. A run whose failed steps cannot be
read SHALL be `code`.

#### Scenario: timeouts at high load {#coding-loop/FR-354/S1}
- **GIVEN** a first red prepush of commit C whose only failures are six test timeouts, at load 63 on a host with 32 turns
- **WHEN** the reactor reads the row
- **THEN** it appends a `classified` row with class `load` naming the six timeouts and the load

#### Scenario: a missing input {#coding-loop/FR-354/S2}
- **GIVEN** a red prepush whose browser tier exited because the Playwright browser was not installed
- **WHEN** the reactor reads the row
- **THEN** the class is `env` and the evidence names the missing browser

#### Scenario: a second red is code {#coding-loop/FR-354/S3}
- **GIVEN** a `load` red of commit C whose rerun was red again with the same timeouts
- **WHEN** the reactor reads the rerun's row
- **THEN** the class is `code`

#### Scenario: an assertion is code {#coding-loop/FR-354/S4}
- **GIVEN** a red prepush at load 2 whose `affected` step failed on an assertion
- **WHEN** the reactor reads the row
- **THEN** the class is `code`

### Requirement: `coding-loop/FR-355` - each class has one rule

The reactor SHALL act on each classified row once, keyed by the row id: for
`load` it SHALL rerun only the failed steps of that commit, once, through the
heavy-run queue, and write a green rerun into the flake ledger with the
steps and the load; for `env` it SHALL set an `env` hold on the repository
and open an inbox item naming the missing input and the command that
provides it, and rerun the run once the hold is lifted; for `lost` it SHALL
rerun the run once; for `code` it SHALL open an inbox item for the
orchestrator naming the commit, the failed steps and the log, and start one
fix lane for that commit and gate unless one is open. An action that fails
to start SHALL leave the row unacted, so the next reactor pass retries it.

#### Scenario: a load red reruns its failed steps {#coding-loop/FR-355/S1}
- **GIVEN** a `load` row for commit C with failed steps `affected` and `canary`
- **WHEN** the reactor acts on it
- **THEN** it queues one heavy run of those two steps on C and no other step, and a second pass over the same row queues nothing

#### Scenario: a green rerun is a flake {#coding-loop/FR-355/S2}
- **GIVEN** the rerun of a `load` row passes
- **WHEN** its row lands
- **THEN** the flake ledger holds a row for each rerun step with the commit, the load and the first run's id, and the commit's verdict is green

#### Scenario: an env red holds the repository {#coding-loop/FR-355/S3}
- **GIVEN** an `env` row naming a missing Playwright browser
- **WHEN** the reactor acts on it
- **THEN** the repository has an `env` hold, the inbox item names the browser and the command that installs it, and lifting the hold queues the run again

#### Scenario: a code red starts one fix lane {#coding-loop/FR-355/S4}
- **GIVEN** two `code` rows for commit C and gate `prepush`, a minute apart
- **WHEN** the reactor acts on both
- **THEN** one inbox item and one fix lane exist for C and `prepush`, and the item lists the failed steps of both rows

#### Scenario: an action that does not start {#coding-loop/FR-355/S5}
- **GIVEN** a `load` row whose rerun could not be queued because the queue was unreachable
- **WHEN** the reactor passes again after the queue returns
- **THEN** it queues the rerun then, once

### Requirement: `coding-loop/FR-356` - an idle red raises an alarm

The host SHALL raise an alarm when a `red` or `lost` row, or an open inbox
item addressed to the orchestrator, has stood for 15 minutes with no queued
or running heavy run and no open fix lane for its repository. The alarm SHALL
go through the host's alert channel once per row or item, then once an hour
while it stands, and SHALL stop when the row is superseded by a green row of
the same gate or the item is answered. The reactor SHALL ping a dead-man
check every five minutes, so a reactor that stops raises the alarm without
it.

#### Scenario: an idle host with a red verdict {#coding-loop/FR-356/S1}
- **GIVEN** a `code` red on main at 03:00, no queued work and no fix lane, because starting the lane failed
- **WHEN** 03:15 passes
- **THEN** one alert names the repository, the gate, the commit and the log, and none other follows before 04:15

#### Scenario: work in flight is not idle {#coding-loop/FR-356/S2}
- **GIVEN** a `load` red whose rerun is queued
- **WHEN** 15 minutes pass with the rerun still queued
- **THEN** no alert is sent

#### Scenario: green clears the alarm {#coding-loop/FR-356/S3}
- **GIVEN** an alarm standing for a red prepush of main
- **WHEN** a green prepush row of a later main lands
- **THEN** the hourly alert stops

#### Scenario: a dead reactor {#coding-loop/FR-356/S4}
- **GIVEN** a reactor that has not pinged for ten minutes
- **WHEN** the dead-man check's grace ends
- **THEN** the alert channel reports the missing reactor, with no help from the host
