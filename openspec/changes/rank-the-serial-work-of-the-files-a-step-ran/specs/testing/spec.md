## ADDED Requirements

### Requirement: `testing/FR-1752` - a test step's serial report ranks only the files it ran

The serial report printed at the end of a test step SHALL rank only the test files of the lanes the step started; a file the step selected and skipped because it passed on its inputs SHALL NOT be a row, and a step that started no lane SHALL print no report.

#### Scenario: a skipped file is not a row {#testing/FR-1752/S1}
- **GIVEN** a store with recorded times for a sync module of 92 s and an async module of 6 s, a selection holding both, and a step that ran only the 6 s module because the other passed on its inputs
- **WHEN** the step ends
- **THEN** its serial report has one row, the 6 s module

#### Scenario: a step that ran nothing prints no report {#testing/FR-1752/S2}
- **GIVEN** a selection whose every file passed on its inputs
- **WHEN** the step ends
- **THEN** it prints no "serial work that bounded the step" line and its status is the one its lanes gave
