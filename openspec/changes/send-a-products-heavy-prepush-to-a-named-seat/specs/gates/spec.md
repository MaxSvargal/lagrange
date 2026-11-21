## ADDED Requirements

### Requirement: `gates/FR-068` - a product's gate settings name a seat, never a host address

The precommit offload, the hand-back and the heavy router SHALL take their
remote host from one seat list: the seats file of the machine and the
seats `.gatehouse.exs` names. `handback: [seat: NAME]` SHALL select a seat
by name, and with no `seat:` the seat whose `repo:` matches the
repository SHALL be used. A `host:` value in `.gatehouse.exs` that holds an
IP address SHALL still be used, and the run SHALL print once the seats-file
row that replaces it.

#### Scenario: a seat from the user's seats file {#gates/FR-068/S1}
- **GIVEN** a fixture repository `app` whose `.gatehouse.exs` has `handback: [seat: "loop"]` and no `host:`, and a user seats file naming seat `loop` for `app`
- **WHEN** the precommit offload plans a move
- **THEN** its host is the seat's host, read from the seats file

#### Scenario: an address still works and is reported {#gates/FR-068/S2}
- **GIVEN** a `.gatehouse.exs` with `handback: [host: "loop@192.0.2.10", repo: "app"]`
- **WHEN** a precommit offloads
- **THEN** it moves to that host, and the output names the seats-file row to write once

#### Scenario: no seat, no move {#gates/FR-068/S3}
- **GIVEN** a `.gatehouse.exs` with `handback: [seat: "loop"]` and no seats file naming `loop`
- **WHEN** `mix precommit` runs over the load ceiling
- **THEN** it runs on the workstation and names `loop` as not found

### Requirement: `gates/FR-069` - a product's heavy gate runs where the router places it

A `Gatehouse.GateSlot.alias/2` with `heavy: true`, run with no arguments of
its own and outside a held run, SHALL enqueue its command in the heavy
queue and follow the ticket until it ends, printing the run's log as it is
written and exiting with the run's status. The router SHALL place it on
another seat when the workstation's load is over its ceiling and that
seat is under its own, and SHALL place it by expected finish time when the
workstation's heavy slots are all held. With no other seat answering, the
run SHALL take the local seat and its route line SHALL name each seat
passed over. A pass recorded by a remote run SHALL satisfy `mix
gatehouse.passed` for the same commit on the workstation.

#### Scenario: an overloaded workstation sends its prepush {#gates/FR-069/S1}
- **GIVEN** a fixture product whose `prepush` alias is `Gatehouse.GateSlot.alias("gatehouse.run prepush", heavy: true)`, a stub load over the ceiling, and a stub seat `loop` under its own
- **WHEN** `mix prepush` runs
- **THEN** the ticket's route line names `loop`, the stub seat's log lines print as they are written, and the exit status is the stub run's

#### Scenario: a held slot routes by finish time {#gates/FR-069/S2}
- **GIVEN** every local heavy slot held by a run with 20 minutes left, a local measured prepush of 13 minutes, and a stub seat whose measured prepush is 10 minutes with an empty queue
- **WHEN** `mix prepush` runs under the load ceiling
- **THEN** it is placed on the stub seat

#### Scenario: a silent seat keeps the run local {#gates/FR-069/S3}
- **GIVEN** the setup of S1 with the stub seat not answering
- **WHEN** `mix prepush` runs
- **THEN** it runs on the local seat, and its route line names `loop` as passed over

#### Scenario: a remote pass counts at home {#gates/FR-069/S4}
- **GIVEN** a prepush of commit C run green on the stub seat of S1
- **WHEN** `mix gatehouse.passed prepush C` runs on the workstation
- **THEN** it exits 0
