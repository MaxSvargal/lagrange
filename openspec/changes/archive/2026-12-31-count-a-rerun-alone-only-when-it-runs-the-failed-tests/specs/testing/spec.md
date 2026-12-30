## ADDED Requirements

### Requirement: `testing/FR-1612` - a rerun alone counts only when it ran the failed tests

A lane's rerun alone of a failed test SHALL count as a pass only when its output shows that it ran every failed test by
name, or the same number of tests with the same names, and it exited 0. A rerun that ran no test, or other tests, SHALL
NOT count as a pass.

#### Scenario: a rerun that selects nothing does not pass {#testing/FR-1612/S1}
- **GIVEN** a lane that failed six tests reported at one `file:LINE`, and a rerun of that line that exits 0 after running 0 tests
- **WHEN** the verdict is decided
- **THEN** the rerun is not a pass for any of the six

#### Scenario: a rerun that ran the named test passes {#testing/FR-1612/S2}
- **GIVEN** a lane that failed one test and a rerun that runs that test by name and exits 0
- **WHEN** the verdict is decided
- **THEN** the verdict is "passes alone" as before

### Requirement: `testing/FR-1613` - a rerun that ran none or other tests is red and names the tests

A rerun that ran 0 tests or other tests than the failed ones SHALL end the lane as "not rerun", which is red and not
flaky, SHALL write no flake ledger pass, and the verdict line SHALL name the tests rerun and the failed tests that were
not.

#### Scenario: the verdict line names both sets {#testing/FR-1613/S1}
- **GIVEN** the lane of `testing/FR-1612/S1`
- **WHEN** the lane ends
- **THEN** it is failed, the line reads `not rerun:` followed by the location, the count of tests run and the names, and the flake ledger has no entry for it
