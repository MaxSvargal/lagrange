## ADDED Requirements

### Requirement: `testing/FR-1592` - a config data file or a test support module selects only its users

A changed file under `config/` that is not a `tests: [globals:]` entry SHALL select the test files whose closure names its path, and a changed module under `test/support` SHALL select the test files whose closure references it. A path built at run time SHALL select every test that reads a file under the same directory. A declared global SHALL keep selecting every test.

#### Scenario: a data file selects its reader {#testing/FR-1592/S1}
- **GIVEN** `config/rates.tsv` read by one test file, not a global, and 40 other test files
- **WHEN** `rates.tsv` changes
- **THEN** the selection is that one test file

#### Scenario: a support module selects its users {#testing/FR-1592/S2}
- **GIVEN** `test/support/fake_clock.ex` used by 3 test files
- **WHEN** it changes
- **THEN** the selection is those 3 files

#### Scenario: a declared global stays wide {#testing/FR-1592/S3}
- **GIVEN** `config/test.exs` listed in `globals`
- **WHEN** it changes
- **THEN** every test file is selected

#### Scenario: a run-time path widens to its directory {#testing/FR-1592/S4}
- **GIVEN** a test that reads `Path.join("config/data", name)`
- **WHEN** any file under `config/data` changes
- **THEN** that test is selected

### Requirement: `testing/FR-1593` - the lane gate runs named test files

`lagrange-lane-gate REPO files:PATH[,PATH...]` SHALL run the named test files as one focused run on a seat, after the prepare line and with no static step. It SHALL refuse a path outside the repository and a file that is not a test file, before taking a seat.

#### Scenario: named files run alone {#testing/FR-1593/S1}
- **GIVEN** a bundle and `files:test/a_test.exs,test/b_test.exs`
- **WHEN** the gate runs
- **THEN** the run line tests exactly those two files and no static step runs

#### Scenario: a bad path is refused {#testing/FR-1593/S2}
- **GIVEN** `files:../x_test.exs`
- **WHEN** the gate is started
- **THEN** it refuses before taking a seat

### Requirement: `testing/FR-1594` - a precommit's selection share is recorded and counted

A precommit's verdict record SHALL carry `selected: N/M` (selected over all test files), and the weekly delivery figures SHALL print the share of precommits with N equal to M.

#### Scenario: the record carries the share {#testing/FR-1594/S1}
- **GIVEN** a precommit that selects 3 of 501 test files
- **WHEN** the verdict is recorded
- **THEN** it carries `selected: 3/501`

#### Scenario: the week counts whole selections {#testing/FR-1594/S2}
- **GIVEN** 10 precommit records of a week, 4 with N equal to M
- **WHEN** the figures print
- **THEN** the share line reads 40%
