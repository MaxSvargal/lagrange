## ADDED Requirements

### Requirement: `testing/FR-1650` - a ci seat on this machine is the local seat

`Gatehouse.HeavyRun.Remote.ci_seats/1` SHALL leave out a configured ci
seat whose host, after any `user@`, is this machine by the test of
`testing/FR-1452` (hostname, its first label, `localhost`, or an
interface address), so the run is admitted by the local seat without an
ssh ask.

#### Scenario: the check host runs its own gate {#testing/FR-1650/S1}
- **GIVEN** `ci: [seats: [check: [host: "loop@127.0.0.1"]]]`
- **WHEN** `ci_seats/1` is read
- **THEN** it returns no seat and a gate run's route names no `check not answering`

### Requirement: `testing/FR-1651` - an unresolvable seat is dropped once

A configured ci or heavy seat whose host resolves through neither the
hosts file nor DNS SHALL be left out of the seats, and the gate run SHALL
print one line naming the seat, the name that did not resolve and the
fix (name it in the hosts file or in `.gatehouse.exs`), instead of
asking it over ssh.

#### Scenario: an alias that resolves nowhere {#testing/FR-1651/S1}
- **GIVEN** a ci seat `check` with host `check` that neither the hosts file nor DNS resolves
- **WHEN** a gate run routes
- **THEN** no ssh to `check` starts and the output has one line `ci seat check: host check does not resolve`
