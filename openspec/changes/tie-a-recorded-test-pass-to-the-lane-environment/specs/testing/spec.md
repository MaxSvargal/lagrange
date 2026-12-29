## ADDED Requirements

### Requirement: `testing/FR-1179` - a recorded pass holds the runtime environment it passed in

A test's key SHALL include, in every closure mode, an environment
fingerprint over the OTP release, the ERTS version, the Elixir version,
the operating system and architecture, and the real path and content
hash of the `sh` that the test's PATH resolves. A pass recorded under one fingerprint SHALL NOT excuse the
test under another.

#### Scenario: a pass under another shell does not excuse the test {#testing/FR-1179/S1}
- **GIVEN** a test recorded passing with `sh` resolving to bash
- **WHEN** the selection is planned with `sh` resolving to dash
- **THEN** the test is unpassed and due

#### Scenario: the same environment keeps the pass {#testing/FR-1179/S2}
- **GIVEN** a test recorded passing under one fingerprint
- **WHEN** the selection is planned again with the same fingerprint
- **THEN** the test is not due

#### Scenario: a symlink to the same shell is the same environment {#testing/FR-1179/S3}
- **GIVEN** a test recorded with `sh` resolving to `/bin/dash`
- **WHEN** it is planned with `sh` a symlink to that file
- **THEN** the test is not due

### Requirement: `testing/FR-1180` - the key is computed for the environment the test runs in

A selection SHALL compute each test's fingerprint from the env the
lane will run the test with, not from the planning process's own, so
the key a recorder writes equals the key a later planner reads for
that lane.

#### Scenario: a lane that puts dash first on PATH is keyed as dash {#testing/FR-1180/S1}
- **GIVEN** a planner whose PATH finds bash and a lane env whose PATH
  finds dash
- **WHEN** the selection is built for that lane
- **THEN** the run file's key for the test equals the key computed
  under the lane env, and differs from the one under the planner env
