## ADDED Requirements

### Requirement: `testing/FR-1510` - a test file with no test is recorded

A recorded test run SHALL record a skip for a selected test file that ran and defined no test, so a later selection with the same key does not select it.

#### Scenario: a file with no test is not selected again {#testing/FR-1510/S1}
- **GIVEN** a selected test file whose module defines no test, run once with the recorder on
- **WHEN** the selection is made again with no change to its key
- **THEN** the file is not selected

### Requirement: `testing/FR-1511` - a prediction reads the file's own times and tier

A test step SHALL predict a file with no duration row from the sum of its recorded per-test times when it has any, before the directory median; SHALL read an item's durations from the tier the item runs in; and SHALL record a file's duration under the tier of the parts that passed.

#### Scenario: per-test rows beat the median {#testing/FR-1511/S1}
- **GIVEN** a file with no duration row, recorded per-test times of 40 and 60 s, and a directory median of 1 s
- **WHEN** the step predicts it
- **THEN** it is predicted at 100 s

#### Scenario: a machine-global item reads the machine-global tier {#testing/FR-1511/S2}
- **GIVEN** a table with no serial lane, and a machine-global file recorded at 119 s in the machine-global tier only
- **WHEN** the step predicts its item
- **THEN** the item is predicted at 119 s

#### Scenario: an excluded part does not set the tier {#testing/FR-1511/S3}
- **GIVEN** a mixed file run with its machine-global tests excluded, whose plain tests pass in 5 s
- **WHEN** the run is recorded
- **THEN** 5 s is stored in the plain tier and nothing in the machine-global tier
