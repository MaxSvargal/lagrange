## ADDED Requirements

### Requirement: `testing/FR-1107` - a gate run takes every test service from the test kit and from nowhere else

When `GATEHOUSE_HERMETIC=1` is set, which every lane the gate starts sets,
the test kit SHALL start its own
PostgreSQL and object-store containers on ports Docker picks, SHALL probe no
fixed address for a store that already answers (the `127.0.0.1:9002` probe
of `LagrangeTestKit.ObjectStore.plan/3` among them), and SHALL ignore every
host variable that names a test server, endpoint or credential
(`DATABASE_URL`, `LAGRANGE_TEST_DATABASE_URL`, `LAGRANGE_DB_HOST`,
`LAGRANGE_DB_PORT`, `LAGRANGE_DB_SUPERUSER`, `LAGRANGE_DB_SUPERPASS`,
`LAGRANGE_TEST_DB_HOST`, `LAGRANGE_TEST_DB_PORT`, `LAGRANGE_TEST_DB_NAME`
and the `LAGRANGE_OBJECTS_*` endpoint, admin and key variables). The values
the kit sets itself for the processes it starts are not host variables.
Before the first
service starts, it SHALL print one line per variable it ignored, naming the
variable and not its value. Each test database SHALL be built empty by the run from the
package's migrations, and a template left by an earlier run SHALL NOT be
reused, so that a migration compiles and runs on every gate run. When Docker does not answer, the run SHALL end `environment` (exit 75,
`testing/FR-1059`) naming the cause, and SHALL NOT fall back to a host
service. With `GATEHOUSE_HERMETIC` unset, the behavior of `testing/FR-019`
and `testing/FR-063` SHALL be unchanged.

#### Scenario: a host database variable is ignored and named {#testing/FR-1107/S1}
- **GIVEN** `GATEHOUSE_HERMETIC=1` and `LAGRANGE_TEST_DATABASE_URL` pointing at a server that must not be touched
- **WHEN** the kit starts the database for a suite
- **THEN** the suite connects to the kit's own container on a port Docker picked, the run prints that the variable was ignored without its value, and the named server received no connection

#### Scenario: no fixed object-store port is probed {#testing/FR-1107/S2}
- **GIVEN** `GATEHOUSE_HERMETIC=1` and a listener on `127.0.0.1:9002` that answers as an object store
- **WHEN** the kit plans the object store
- **THEN** it starts its own container, the listener on 9002 receives no connection, and the suite's endpoint is the container's

#### Scenario: a template from an earlier run is not reused {#testing/FR-1107/S3}
- **GIVEN** `GATEHOUSE_HERMETIC=1`, a template left by an earlier run, and a migration that prints a compile warning
- **WHEN** the suite runs twice on one machine
- **THEN** both runs build the template from the migrations, and both show the warning

#### Scenario: no Docker is an environment end, not a fallback {#testing/FR-1107/S4}
- **GIVEN** `GATEHOUSE_HERMETIC=1`, a Docker that does not answer, and a homebrew-style server listening on 5432 with the old login
- **WHEN** a suite that needs the database starts
- **THEN** the run ends `environment` with exit 75 naming Docker, and the server on 5432 receives no connection

#### Scenario: a bare run keeps the developer fallback {#testing/FR-1107/S5}
- **GIVEN** `GATEHOUSE_HERMETIC` unset, no Docker and `DATABASE_URL` naming a developer's server
- **WHEN** a bare `mix test` runs
- **THEN** it uses that server as `testing/FR-063` says
