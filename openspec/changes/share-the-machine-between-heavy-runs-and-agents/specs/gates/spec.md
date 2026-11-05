## ADDED Requirements

### Requirement: `gates/FR-002` - the machine's slot count and each run's share of it

The heavy-run slot count SHALL be the integer in the machine file
`heavy-slots` under the state directory of `testing/FR-935` when it holds
one, else the smaller of the schedulers over 6 and the total memory less
8 GiB over 8 GiB, at least 1, read from the machine's totals and never
from what is free at the moment, so every process on the machine computes
the same count. `Gatehouse.Budget.plan/2` SHALL take the slot count among
its inputs and SHALL compute its CPU bound over at most the schedulers
divided by the slot count and its memory bound over at most the total
memory less the reserve divided by the slot count, each still capped by
what is idle and available. `mix gatehouse.heavy --status` SHALL print the
slot count and where it came from, each held slot with its class, label,
pid, directory and start, the holder of the Docker turn, and the queue in
the order it will be served; `--json` SHALL print the same as one JSON
object. It SHALL exit 0 and take no slot. `mix gatehouse.heavy --class
landing -- COMMAND` SHALL queue its command in the `landing` class; the
default class SHALL be `run`.

#### Scenario: derived from the machine {#gates/FR-002/S1}
- **GIVEN** no machine file, 14 schedulers and 36 GiB of total memory
- **WHEN** the slot count is read
- **THEN** it is 2

#### Scenario: a small machine {#gates/FR-002/S2}
- **GIVEN** no machine file, 4 schedulers and 8 GiB of total memory
- **WHEN** the slot count is read
- **THEN** it is 1

#### Scenario: a person pins it {#gates/FR-002/S3}
- **GIVEN** a machine file holding `3` on the machine of S1
- **WHEN** the slot count is read
- **THEN** it is 3, and `--status` names the file as its source

#### Scenario: a run plans within its share {#gates/FR-002/S4}
- **GIVEN** inputs of 16 schedulers all idle, 64 GiB total and 60 GiB available, a lane cost of 2 GiB, and a slot count of 4
- **WHEN** `Gatehouse.Budget.plan/2` runs
- **THEN** its CPU bound is computed over 4 schedulers, its memory bound over a quarter of 64 GiB less the reserve, and the reason names the slot share

#### Scenario: the status {#gates/FR-002/S5}
- **GIVEN** two slots, one held by `mix prepush` in `/w/a`, the Docker turn held by a Molecule scenario, and waiters of class `run` and `landing` queued in that order
- **WHEN** `mix gatehouse.heavy --status --json` runs
- **THEN** it exits 0, takes no slot, and its object lists the count with its source, the holder with its class, label, pid and directory, the Docker turn's holder, and the queue with the `landing` waiter first

#### Scenario: a landing command {#gates/FR-002/S6}
- **GIVEN** one slot held and a waiter of class `run` queued
- **WHEN** `mix gatehouse.heavy --class landing -- true` runs
- **THEN** it runs as soon as the holder is out, before the `run` waiter, and exits 0
