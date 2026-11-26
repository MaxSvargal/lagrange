## ADDED Requirements

### Requirement: `testing/FR-1500` - a test that fails alone names how its host differs

Each gate run SHALL record its environment: OS and architecture, scheduler
count, Elixir and OTP versions, the names of the environment variables set,
the executables found on `PATH` from a configured list, and whether Docker is
rootless. It SHALL NOT record or print any variable's value. When a test
fails alone and a recorded pass of the same test file exists from another
environment, the `fails alone` report SHALL list each field that differs
between the two records, a variable name present in only one of them
included.

#### Scenario: the report names a variable set only on the passing machine {#testing/FR-1500/S1}
- **GIVEN** a recorded pass of a test file from an environment that set `DEMO_MODE`, and a run where it is unset in which that test fails alone
- **WHEN** the run reports the failure
- **THEN** the `fails alone` report names `DEMO_MODE` as set only on the passing machine, and prints no value

#### Scenario: no pass on record, no difference line {#testing/FR-1500/S2}
- **GIVEN** a test that fails alone with no recorded pass of its file
- **WHEN** the run reports the failure
- **THEN** the report is as today, with no difference line
