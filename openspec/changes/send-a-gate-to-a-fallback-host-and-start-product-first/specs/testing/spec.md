## ADDED Requirements

### Requirement: `testing/FR-9184` - a fallback seat takes a gate only when no other seat has room

A check row of the fleet file with `fallback: true` SHALL come last among a
loop host's derived check hosts and seats, and its entry in the seats file
SHALL carry `fallback: true`. The route of a run SHALL take a fallback seat
only when no other remote seat has room, and its line SHALL then end with
`(fallback: no other seat has room)`. A loop gate that a seat refused SHALL be
sent once to a fallback seat of the repository before it runs on this host.
Every gate run claimed on a fallback seat SHALL carry `--fallback`, so that
seat admits it only while its CPU busy share, steal counted, is under its
ceiling (`coding-loop/FR-1919`) and runs it under its CPU quota
(`testing/FR-9162`).

#### Scenario: the primary over its ceiling {#testing/FR-9184/S1}
- **GIVEN** a primary seat at load 173 over its ceiling 96 and a fallback seat at load 4 under its ceiling 24
- **WHEN** a precommit is routed
- **THEN** the fallback seat takes it and the line ends with `(fallback: no other seat has room)`

#### Scenario: a primary with room keeps the run {#testing/FR-9184/S2}
- **GIVEN** a primary seat under its ceiling with fewer free cores than a fallback seat
- **WHEN** a precommit is routed
- **THEN** the primary seat takes it

#### Scenario: no seat with room {#testing/FR-9184/S3}
- **GIVEN** a primary and a fallback seat each over its ceiling
- **WHEN** a precommit is routed
- **THEN** it runs here with `(overflow: no seat has room)`

#### Scenario: the fleet marks the fallback row {#testing/FR-9184/S4}
- **GIVEN** a fleet whose fallback check row is listed before the other check row of a loop host's product
- **WHEN** the loop host's values are derived
- **THEN** the fallback row is the last seat and check host, and only it carries `fallback: true`
