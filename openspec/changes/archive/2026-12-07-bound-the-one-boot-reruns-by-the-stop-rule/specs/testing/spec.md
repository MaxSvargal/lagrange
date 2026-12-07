## RENAMED Requirements

- FROM: `### Requirement: `testing/FR-1471` - the failed tests of a partition rerun in one boot`
- TO: `### Requirement: `testing/FR-1471` - the failed tests of a partition rerun in at most three boots`
- FROM: `### Requirement: `testing/FR-1472` - the rerun partitions run in parallel`
- TO: `### Requirement: `testing/FR-1472` - the rerun partitions run in parallel when every failure is rerun`

## MODIFIED Requirements

### Requirement: `testing/FR-1471` - the failed tests of a partition rerun in at most three boots

The rerun phase SHALL run all failed tests of a partition in one `mix test` boot with `--repeat-until-failure 2`, so that each runs three times. When a round of that boot fails, the phase SHALL boot again with the tests that have not failed yet, for the rounds left, and SHALL boot at most three times a partition. A failed test without a location, such as a failed `setup_all`, SHALL get a boot of its own, and a boot that ends naming no failed test SHALL fall back to one boot per test.

#### Scenario: seventeen failures need at most one boot per partition {#testing/FR-1471/S1}
- **GIVEN** a prepush with 8 partitions and 17 failed tests that pass alone
- **WHEN** the rerun phase runs
- **THEN** it boots `mix test` at most 8 times, once per partition that has failures

#### Scenario: a red round does not cut the other tests' runs short {#testing/FR-1471/S2}
- **GIVEN** a partition with two failed tests, one of which fails on its first rerun
- **WHEN** the rerun phase runs
- **THEN** the other test runs three times in all, over at most three boots

### Requirement: `testing/FR-1472` - the rerun partitions run in parallel when every failure is rerun

With `GATEHOUSE_KEEP_GOING=1` the rerun partitions SHALL run in parallel within the lane budget of the host. Under the stop rule of `testing/FR-1302` they SHALL run one after another in the order their lanes failed.

#### Scenario: reruns overlap {#testing/FR-1472/S1}
- **GIVEN** `GATEHOUSE_KEEP_GOING=1`, failures in 4 partitions and a budget for 4 lanes
- **WHEN** the rerun phase runs
- **THEN** the 4 rerun boots run at the same time

#### Scenario: the stop rule keeps reruns in order {#testing/FR-1472/S2}
- **GIVEN** the stop rule and failures in 2 partitions
- **WHEN** the first partition's rerun confirms a failure
- **THEN** the second partition is not rerun and its tests are named not rerun
