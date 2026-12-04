## ADDED Requirements

### Requirement: `platform/FR-342` - the starter's docker calls raise a named error

Each `docker` call of the starter product's release boot (`platform/FR-076`)
that exits non-zero SHALL raise an error naming the docker subcommand and
arguments, its exit status and its output with stderr included, and SHALL
NOT raise a match error. The `packages compile alone` step SHALL report such a
raise as environment, without the compiler's fix hint.

#### Scenario: a failed docker run is named {#platform/FR-342/S1}
- **GIVEN** a docker stub whose `run -d` prints a container id and `address already in use` and exits 125 every time
- **WHEN** the starter's boot runs
- **THEN** it raises a message that starts `starter product: docker run` and holds `exited 125` and `address already in use`, and no `MatchError` is raised

### Requirement: `platform/FR-343` - the starter's Postgres survives a port bind race

When the starter's `docker run` of its Postgres fails with output holding
`address already in use`, the starter SHALL remove that container and run it
again, at most three tries in all. With `LAGRANGE_STARTER_PG_PORTS=FROM-TO`
set, each try SHALL bind a port of that range on 127.0.0.1 instead of a port
docker picks. Any other docker failure SHALL raise at once.

#### Scenario: a bind race passes on the second try {#platform/FR-343/S1}
- **GIVEN** a docker stub whose first `run -d` fails with `address already in use` and second succeeds
- **WHEN** the starter's boot runs
- **THEN** the stub saw `rm -f` of the first container id and two `run` calls, and the boot goes on to its migrate stage

#### Scenario: another failure is not retried {#platform/FR-343/S2}
- **GIVEN** a docker stub whose `run -d` fails with `no such image`
- **WHEN** the starter's boot runs
- **THEN** it raises after one `run` call
