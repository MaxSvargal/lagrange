## ADDED Requirements

### Requirement: `coding-loop/FR-1634` - the seat report moves the first clone only when another seat is free

The seat report of `lagrange-lane-gate REPO heavy seat` SHALL move an idle first clone (`coding-loop/FR-771`) only when a seat other than seat 1 is unheld, and SHALL write one log line when it moved. With every other seat held it SHALL answer from the clone as it is and leave the move to the next report.

#### Scenario: a seat report with the other seats held leaves seat 1 alone {#coding-loop/FR-1634/S1}
- **GIVEN** a host of two seats where seat 2 is held, and a first clone older than the mirror's default branch
- **WHEN** the seat report runs
- **THEN** seat 1's lock directory is never created, the clone stays at its commit, and a report with seat 2 free moves it and logs the move

### Requirement: `coding-loop/FR-1635` - a borrowed tie drops at most 60 s of transport and is counted

A route SHALL drop at most 60 s of the transport of a borrowed figure when it weighs it (`coding-loop/FR-772`), and the route line of a run whose remote figure was borrowed SHALL carry the run's wall once the run ends beside the local estimate.

#### Scenario: a long transport is capped {#coding-loop/FR-1635/S1}
- **GIVEN** a remote seat with a borrowed figure of 1321 s, a transport of 300 s and a local estimate of 1400 s
- **WHEN** the route decides
- **THEN** the remote finish is weighed as 1321 + 300 - 60 s, and the run goes local

#### Scenario: a borrowed run's wall is named {#coding-loop/FR-1635/S2}
- **GIVEN** a run routed to a seat on a borrowed figure that ends after 900 s against a local estimate of 700 s
- **WHEN** the run ends
- **THEN** its route line names the borrowed figure, 900 s and 700 s

### Requirement: `coding-loop/FR-1636` - a seat row by an SSH alias of this host is the local seat

`Remote.seats/2` SHALL read the `hostname` of a seat row's host from `ssh -G` (which opens no connection) and SHALL drop the row when that is this machine as the row's user, by the rule of `coding-loop/FR-773`. When `ssh -G` fails the row SHALL stay a seat.

#### Scenario: an alias of this host is dropped {#coding-loop/FR-1636/S1}
- **GIVEN** an `~/.ssh/config` with `Host loophost` and `HostName` an address of this machine, and a hand-back row `loophost`
- **WHEN** the seats are listed
- **THEN** the row is not a remote seat, and a row `otherhost` whose `HostName` is another address stays one

| Item | Baseline | Target |
|---|---|---|
| Precommit refusals naming the seat report (2026-11-28) | not counted | 0 |
| Self-asks over SSH by an alias row | not counted | 0 |

## Impact

- `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, `packages/gatehouse/lib/gatehouse/heavy_run/route.ex`, `packages/gatehouse/lib/gatehouse/heavy_run/remote.ex`.
