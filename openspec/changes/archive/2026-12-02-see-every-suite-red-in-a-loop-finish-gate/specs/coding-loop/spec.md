## ADDED Requirements

### Requirement: `coding-loop/FR-1980` - a loop prepush runs every suite lane

The runner SHALL run its `prepush` finish gate and landing gate with
`GATEHOUSE_KEEP_GOING=1` in the gate's own environment, local or routed,
so a red suite lane leaves every other suite lane running to its end. A
red step that runs before the suites SHALL still end the run before the
suites start.

#### Scenario: two red lanes in one run {#coding-loop/FR-1980/S1}
- **GIVEN** a change whose tree fails one test in lane A and one in lane B
- **WHEN** the loop's finish gate runs
- **THEN** its log has no "not started after the first failure" line and names both failures

### Requirement: `coding-loop/FR-1981` - one repair takes every red lane

A finish-gate repair task's text SHALL list the first error and the
failed test files of every red lane of the run it repairs.

#### Scenario: the repair names both lanes {#coding-loop/FR-1981/S1}
- **GIVEN** the run of `coding-loop/FR-1980/S1`
- **WHEN** the runner opens `finish-gate-1`
- **THEN** its text names lane A's and lane B's first errors
