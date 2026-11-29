## ADDED Requirements

### Requirement: `coding-loop/FR-648` - the steward writes the day's figures and raises only breaches

Each steward pass SHALL append one `host_load` sample to the journal. The first pass of a UTC day SHALL append one `vitals` event and one line of the previous day's figures to the steward's vitals log, and SHALL run the debt due writer. A breach of `verification/FR-1379` SHALL send one push alert through the host's alert channel when it starts and one when it clears, and none while it stands. A failure of any of these SHALL be printed and SHALL NOT fail the pass.

#### Scenario: one line a day {#coding-loop/FR-648/S1}
- **GIVEN** a steward that runs three passes on one UTC day
- **WHEN** the journal and the vitals log are read
- **THEN** they hold three `host_load` events, one `vitals` event and one line

#### Scenario: a standing breach alerts once {#coding-loop/FR-648/S2}
- **GIVEN** a load per core of 3 over three passes, then 1 on the fourth
- **WHEN** the passes run
- **THEN** one alert is sent on the first pass and one `cleared` alert on the fourth, and none on the second and third

#### Scenario: a failing alert channel {#coding-loop/FR-648/S3}
- **GIVEN** an alert channel that returns an error
- **WHEN** a pass with a breach runs
- **THEN** the pass ends, the error is printed and the breach is tried again on the next pass
