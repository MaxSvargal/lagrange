## ADDED Requirements

### Requirement: `testing/FR-12209` - with no Docker, the kit starts the installed PostgreSQL

When no server is named and Docker does not answer, a run SHALL use a
PostgreSQL server the kit starts from the installed binaries whose major
version is the pinned image's. The server SHALL have the container's
settings and login, listen on 127.0.0.1 alone and keep time in UTC. Runs of
one account SHALL share it. It SHALL stop itself and remove its data after
the idle minutes of `testing/FR-1498`. A run that asks for a server of its
own SHALL get one and remove it at its end. With neither Docker nor those
binaries, the run SHALL stop with one line that names Docker, the installed
PostgreSQL and `DATABASE_URL`.

#### Scenario: two runs share the installed server {#testing/FR-12209/S1}
- **GIVEN** no named server, no answer from Docker and PostgreSQL installed in the pinned major version
- **WHEN** two runs open their databases
- **THEN** each has its own database on one server that keeps time in UTC

#### Scenario: an idle server stops and leaves nothing {#testing/FR-12209/S2}
- **GIVEN** a server the kit started from the installed binaries
- **WHEN** no client was connected for its idle time
- **THEN** the server is stopped and its directory is gone

#### Scenario: a server of a run's own goes with the run {#testing/FR-12209/S3}
- **GIVEN** a run that asked for a server of its own
- **WHEN** the run closes
- **THEN** that server is stopped, its directory is gone, and the shared server still answers

#### Scenario: another major version is not used {#testing/FR-12209/S4}
- **GIVEN** installed binaries of another major version than the pinned image's
- **WHEN** the kit looks for binaries
- **THEN** it finds none, and the run's last line names Docker, the installed PostgreSQL and `DATABASE_URL`
