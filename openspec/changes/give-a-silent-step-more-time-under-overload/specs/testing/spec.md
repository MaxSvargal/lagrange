## ADDED Requirements

### Requirement: `testing/FR-12211` - a silent step gets four silences under overload

While a gate runs, a step whose silence passed the limit of `testing/FR-9173` SHALL run on when the highest load of the seat over that silence was at or over the seat's ceiling, and SHALL be stopped as that requirement says once its silence passed four times the limit. The message SHALL name the limit that ended the step. When no load was read, one limit SHALL count.

#### Scenario: a silent step on an overloaded seat runs to its end {#testing/FR-12211/S1}
- **GIVEN** a silence of 0.6 s and a seat over its ceiling
- **WHEN** a step prints nothing for 1.2 s and ends
- **THEN** the step passes

#### Scenario: a hung step on an overloaded seat is stopped after four silences {#testing/FR-12211/S2}
- **GIVEN** a silence of 0.6 s and a seat over its ceiling
- **WHEN** a step waits 60 s printing nothing
- **THEN** it is stopped and failed after 2.4 s or more, and its message names the longer limit

#### Scenario: the load over the silence decides {#testing/FR-12211/S3}
- **GIVEN** a seat with ceiling 21 whose load was 30 and fell to 1
- **WHEN** the gate asks for the time before the fall and for the time after it
- **THEN** the seat was busy over the first and not over the second
