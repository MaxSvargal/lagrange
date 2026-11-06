## ADDED Requirements

### Requirement: `testing/FR-1076` - a broken Docker VM ends the gate as an environment failure

When Docker is installed and a gate run has a due `:integration_docker`
lane, the gate SHALL check, before the first such lane starts, that
`docker info` answers 0 within 10 s and that a named volume can be
created and removed within 10 s. A failed check SHALL end the run with
the `environment` status of `testing/FR-1059`, kind `docker`, naming the
failed command, the first line of its output and the fix, SHALL exit 75,
and SHALL start no `:integration_docker` lane. A step whose output holds
`Read-only file system` with a Docker signature SHALL be confirmed as
kind `docker` when the volume check fails at the step's end. With no
`docker` executable the tier SHALL be reported as not run, as before.

#### Scenario: a read-only VM stops the Docker lanes {#testing/FR-1076/S1}
- **GIVEN** a `docker` on the PATH whose `info` answers 0 and whose `volume create` fails with `Read-only file system`, and a gate run with one due Docker lane and one due unit lane
- **WHEN** the gate runs
- **THEN** it prints `environment:` with kind `docker`, `volume create` and `Read-only file system`, exits 75, runs the unit lane, and starts no Docker lane

#### Scenario: a daemon that does not answer in time {#testing/FR-1076/S2}
- **GIVEN** a `docker` on the PATH whose `info` sleeps 15 s
- **WHEN** the gate runs with a due Docker lane
- **THEN** it ends `environment` with kind `docker` naming `docker info` and the 10 s limit, within 12 s of the check's start

#### Scenario: a healthy daemon runs the tier {#testing/FR-1076/S3}
- **GIVEN** a `docker` on the PATH whose `info`, `volume create` and `volume rm` answer 0
- **WHEN** the gate runs with a due Docker lane
- **THEN** the Docker lane starts and no probe volume is left

#### Scenario: a step's read-only failure is confirmed as docker {#testing/FR-1076/S4}
- **GIVEN** a fixture step whose output holds `docker: Error response from daemon` and `Read-only file system`, a writable `_build`, and a `docker` whose `volume create` fails
- **WHEN** the step ends
- **THEN** the step reads `ENVIRONMENT` with kind `docker`, not `failed`
