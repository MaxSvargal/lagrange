## ADDED Requirements

### Requirement: `testing/FR-1404` - a suite does not read its caller's gate or loop variables

Before any test of a suite runs, `Gatehouse.Tests.Recorder.attach/0`
SHALL delete from the suite's environment every variable whose name
starts with `GATEHOUSE_` or `LAGRANGE_LOOP_`, except the variables named
in one list kept in `Gatehouse.Tests.CallerEnv`: those the gate itself
sets for the suites it runs. The list SHALL hold every such name the
gate's code passes to a suite's environment, so a variable the gate adds
without adding it to the list fails a test. A test that needs one of the
deleted variables SHALL set it itself.

#### Scenario: the caller's base reaches no test {#testing/FR-1404/S1}
- **GIVEN** `GATEHOUSE_BASE` set to a commit the test repositories do not share
- **WHEN** `mix test test/mix/tasks/gatehouse_run_test.exs` runs in `packages/gatehouse`
- **THEN** every test of that file passes, as it does with the variable unset

#### Scenario: the gate's own variables stay {#testing/FR-1404/S2}
- **GIVEN** `GATEHOUSE_TEST_PASSES` and `GATEHOUSE_BASE` set before a fixture suite starts
- **WHEN** the suite's helper attaches the recorder
- **THEN** the suite reads `GATEHOUSE_TEST_PASSES` unchanged and `GATEHOUSE_BASE` as unset

#### Scenario: a new gate variable must be listed {#testing/FR-1404/S3}
- **GIVEN** the gate's code under `packages/gatehouse/lib`
- **WHEN** the list test collects each `GATEHOUSE_` or `LAGRANGE_LOOP_` name that code puts into a suite's environment
- **THEN** each collected name is in the list of `Gatehouse.Tests.CallerEnv`, and a fixture source that adds an unlisted name fails the test
