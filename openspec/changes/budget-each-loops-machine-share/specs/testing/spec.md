## ADDED Requirements

### Requirement: `testing/FR-1104` - the test kit clones templates on a named database server

When `LAGRANGE_DB_HOST` or `DATABASE_URL` names a server and the kit's
role holds `CREATEDB`, the kit SHALL build the template for the suite's
role and migrations hash once on that server, as it does on its own
container (`testing/FR-063`, `testing/FR-921`), and SHALL create each
suite's database from it with `STRATEGY FILE_COPY`. The template's name
SHALL carry the role, so two roles on one server never share one. When
the role lacks `CREATEDB` the kit SHALL migrate as today and SHALL print
once per run why it did not clone. Two runs building the same template
at once SHALL build it once.

#### Scenario: a named server with CREATEDB clones {#testing/FR-1104/S1}
- **GIVEN** `LAGRANGE_DB_HOST` naming a server and a role with `CREATEDB`
- **WHEN** two suites run one after the other with unchanged migrations
- **THEN** the first builds the template and both databases are clones of it, and the second run runs no migration

#### Scenario: a role without CREATEDB migrates and says so {#testing/FR-1104/S2}
- **GIVEN** a named server and a role without `CREATEDB`
- **WHEN** a suite runs
- **THEN** it migrates as today and the run prints once that the role cannot create databases

#### Scenario: two roles keep their own templates {#testing/FR-1104/S3}
- **GIVEN** roles `a_test` and `b_test` on one server with the same migrations
- **WHEN** each runs a suite
- **THEN** each has its own template, named with its role

### Requirement: `testing/FR-1105` - the load sizing reads the limits of the run's cgroup

When the run's cgroup (version 2), or an ancestor below the root, sets
`cpu.max` to a quota or `memory.max` to a number, the machine figures
the load sizing reads (`testing/FR-901`) SHALL be the smaller of the
machine's and those limits: cores as the quota divided by the period,
rounded down, at least 1; memory as the lowest `memory.max` on the
path. With no cgroup limit, or on a machine without cgroup version 2,
the figures SHALL be the machine's as today.

#### Scenario: a slice with four cores {#testing/FR-1105/S1}
- **GIVEN** a 16-core machine and a run whose slice has `cpu.max` `400000 100000` and `memory.max` 8 GiB
- **WHEN** the load sizing reads the machine
- **THEN** it reads 4 cores and 8 GiB

#### Scenario: no limit {#testing/FR-1105/S2}
- **GIVEN** a run whose cgroup path has `cpu.max` `max 100000` and `memory.max` `max`
- **WHEN** the load sizing reads the machine
- **THEN** it reads the machine's cores and memory
