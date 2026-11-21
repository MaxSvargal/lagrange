## ADDED Requirements

### Requirement: `testing/FR-1471` - the failed tests of a partition rerun in one boot

The rerun phase SHALL run all failed tests of a partition in one `mix test` boot, repeating each three times, instead of one boot per test.

#### Scenario: seventeen failures need at most one boot per partition {#testing/FR-1471/S1}
- **GIVEN** a prepush with 8 partitions and 17 failed tests that pass alone
- **WHEN** the rerun phase runs
- **THEN** it boots `mix test` at most 8 times, once per partition that has failures

### Requirement: `testing/FR-1472` - the rerun partitions run in parallel

The rerun partitions SHALL run in parallel within the lane budget of the host.

#### Scenario: reruns overlap {#testing/FR-1472/S1}
- **GIVEN** failures in 4 partitions and a budget for 4 lanes
- **WHEN** the rerun phase runs
- **THEN** the 4 rerun boots run at the same time

### Requirement: `testing/FR-1473` - a test that fails alone stays red

A test that fails in any repeat of its rerun SHALL be reported red, and a test that passes all repeats SHALL be recorded in the flake ledger as before.

#### Scenario: a real failure is not hidden by batching {#testing/FR-1473/S1}
- **GIVEN** two failed tests in one partition, one of which fails every run
- **WHEN** the rerun phase runs
- **THEN** that test is red and the other is recorded as a flake
