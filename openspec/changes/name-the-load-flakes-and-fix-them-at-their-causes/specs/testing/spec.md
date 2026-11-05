## ADDED Requirements

### Requirement: `testing/FR-1047` - a flake is reproduced under load by one command

`mix gatehouse.flake <path>[:line] --repeat N --load K` SHALL run the
named test file, or the test at that line, N times in the package the
path belongs to, each run with a fresh seed, while K CPU-bound OS
processes per online scheduler run beside it. It SHALL print each
failing run's seed and first failure, and a summary of N runs and F
failures, and SHALL exit non-zero when F is above 0. No load process
SHALL remain after it exits, including when a run is interrupted.

#### Scenario: a test that fails only when slow {#testing/FR-1047/S1}
- **GIVEN** a fixture test that fails when a 50 ms computation takes longer than 60 ms
- **WHEN** `mix gatehouse.flake` runs it with `--repeat 5 --load 4`
- **THEN** the summary counts at least one failure, each failure line holds a seed, and the exit status is non-zero

#### Scenario: a steady test {#testing/FR-1047/S2}
- **GIVEN** a fixture test with no timing assertion
- **WHEN** `mix gatehouse.flake` runs it with `--repeat 5 --load 4`
- **THEN** the summary reads 5 runs and 0 failures, five distinct seeds are printed, and the exit status is 0

#### Scenario: no load is left behind {#testing/FR-1047/S3}
- **GIVEN** a run of S2 interrupted after its second repeat
- **WHEN** the task exits
- **THEN** no load process it started is alive

### Requirement: `testing/FR-1048` - the telemetry rule reports in every env

The source rule that checks telemetry call sites against the events
declared by the modules in the `telemetry_declared` row SHALL give the
same findings under `MIX_ENV=dev` as under `MIX_ENV=test` for one tree.
When a declared module's `events/0` raises, the step SHALL fail with a
finding naming the module and the raised message, and SHALL NOT end the
gate run with a crash.

#### Scenario: a declared module that raises {#testing/FR-1048/S1}
- **GIVEN** a fixture package whose `telemetry_declared` module raises `ArgumentError` from `events/0`
- **WHEN** `mix gatehouse.run precommit` runs under `MIX_ENV=dev`
- **THEN** the telemetry step fails with a finding naming the module and the error's message, and the other steps still run

#### Scenario: Lagrange's tree in dev and test {#testing/FR-1048/S2}
- **GIVEN** the Lagrange checkout
- **WHEN** the telemetry step runs once under `MIX_ENV=dev` and once under `MIX_ENV=test`
- **THEN** both runs pass with the same findings
