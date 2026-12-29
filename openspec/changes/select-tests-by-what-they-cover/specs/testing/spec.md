## ADDED Requirements

### Requirement: `testing/FR-1381` - a coverage run records what each test file executed

A test run with coverage recording on SHALL record, for each test file, the
repository modules whose code ran while one of that file's test modules ran,
and, for each app, the repository modules whose code ran while none of its
test modules ran or that were loaded before recording started; a module
whose code ran while several test modules ran SHALL be recorded for each of
them. The merged map SHALL also hold the commit the run checked out and a
format version, and SHALL be stored as one commit under the ref
`refs/gatehouse/coverage` whose message names that commit, replacing the map
the ref held.

#### Scenario: a module counts for the test module that ran it {#testing/FR-1381/S1}
- **GIVEN** test file A runs module X, test file B runs module Y, and the two run one after the other
- **WHEN** the run's recording is merged
- **THEN** the map records X for A and Y for B, and neither for the other

#### Scenario: concurrent test modules share what ran {#testing/FR-1381/S2}
- **GIVEN** test files A and B run at the same time and only A's tests run module X
- **WHEN** the run's recording is merged
- **THEN** the map records X for both A and B

#### Scenario: code run outside every test module counts for the app {#testing/FR-1381/S3}
- **GIVEN** the app's test helper runs module H before any test module starts
- **WHEN** the run's recording is merged
- **THEN** the map records H in the app's load set and in no test file's set

#### Scenario: the ref holds one map, keyed by its commit {#testing/FR-1381/S4}
- **GIVEN** a map published for commit C1 and then one for commit C2
- **WHEN** the ref is read
- **THEN** it returns the map of C2 with C2 as its commit, and the ref's commit message names C2
