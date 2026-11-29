## ADDED Requirements

### Requirement: `deployment/FR-482` - a lane-gate run can be started detached

`lagrange-lane-gate REPO GATE --detach < BUNDLE` SHALL keep the bundle in a
new run directory named by a run id under the logs directory, start the
entry for `REPO GATE` with that bundle as a `systemd --user` unit of its
own, and wait until that entry has printed its seat line or ended. It SHALL
then print what that entry printed and, once it started or joined a run,
`lane-gate: run ID of REPO detached`, and exit 0; an entry that refused
SHALL make it exit with that entry's status.

The detached entry SHALL claim, join and run as an attached one
(`deployment/FR-370`, `deployment/FR-447`, `deployment/FR-448`), with its
output, its run's log and its exit kept in the run directory. It SHALL
count as a client that never leaves, so `deployment/FR-446` never stops its
run, and the run's wall time SHALL still stop it. An entry started without
`--detach` SHALL behave as before.

#### Scenario: a detach returns while the gate runs {#deployment/FR-482/S1}
- **GIVEN** a prepush gate that prints a line and runs for 10 s
- **WHEN** a bundle is sent with `--detach`
- **THEN** the entry exits 0 before the gate ends, having printed the seat line and `lane-gate: run ID of demo detached`, and the run directory later holds the gate's whole output and exit 0

#### Scenario: a detached run has no client to lose {#deployment/FR-482/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, `LANE_GATE_POLL_S=1` and a gate that runs for 4 s and exits 3
- **WHEN** the run is started with `--detach` and its client is gone
- **THEN** the seat's unit is never stopped, the run ends with exit 3 and the seat is free

### Requirement: `deployment/FR-483` - a detached run is attached to and asked by its id

`lagrange-lane-gate REPO attach ID` SHALL print the run's state line, copy
the run's log from its start to its standard output as it grows, print the
state line again once the run ended and exit with the run's status.
`lagrange-lane-gate REPO status ID` SHALL print the state line and exit 0.
The state line SHALL read `lane-gate: run ID of REPO, gate GATE, tree TREE,
STATE`, with STATE `running`, `exit N` once the run ended, or `lost` when
its entry is gone without an exit, and TREE `-` until the bundle was read.
An attach of a lost run SHALL exit 75. An id with no run directory SHALL be
refused with exit 2. An attach whose own client leaves SHALL end without
touching the run. A detach SHALL remove run directories older than 7 days.

#### Scenario: an attach follows a running run to its end {#deployment/FR-483/S1}
- **GIVEN** a detached run of tree T whose gate prints `first`, runs 4 s, prints `last` and exits 5
- **WHEN** `attach ID` is run 1 s after the detach
- **THEN** it prints the state line with `gate prepush, tree T, running`, then `first` and `last`, then the state line with `exit 5`, and exits 5

#### Scenario: status reads a run's state {#deployment/FR-483/S2}
- **GIVEN** a detached run whose gate runs 3 s and exits 0
- **WHEN** `status ID` is asked while it runs, after it ended, and for an unknown id
- **THEN** it prints `running`, then `exit 0`, each exiting 0, and refuses the unknown id with exit 2
