## ADDED Requirements

### Requirement: `deployment/FR-533` - a detached lane-gate run that cannot start now waits in arrival order

When `lagrange-lane-gate REPO GATE --detach < BUNDLE` finds every lane-gate
seat of REPO held, or the load over the ceiling of `deployment/FR-449`, it
SHALL NOT refuse the run.

Instead it SHALL:
- Keep the bundle in the run's directory, as `deployment/FR-482` does.
- Write the run into REPO's queue on the host, stamped with its arrival
  time.
- Print `lane-gate: run ID of REPO queued N`, where N is the run's place,
  and exit 0.

When a seat frees and the load is under the ceiling, the queued run that
arrived first SHALL take the seat and run as a detached run. The aged heavy
run of `deployment/FR-449` SHALL still go before it. No later entry,
detached or attached, SHALL take a free seat while an earlier queued run of
the same repository can take it.

A detach of the same REPO, GATE and tree as a queued run SHALL print that
run's id and place and SHALL NOT write a second queue entry. A tree that is
already running SHALL be joined as `deployment/FR-447` says.

An entry started without `--detach` SHALL refuse with exit 75 as before.

#### Scenario: a detach behind held seats is queued and runs in its turn {#deployment/FR-533/S1}
- **GIVEN** `demo` with 2 lane-gate seats, both held by gates that run for 4 s
- **WHEN** trees A and then B are sent with `--detach`, 1 s apart
- **THEN** each entry exits 0 at once, printing `queued 1` for A and `queued 2` for B. When the first seat frees, A takes it, and B takes the next one

#### Scenario: a later entry does not pass a queued run {#deployment/FR-533/S2}
- **GIVEN** the held seats of S1 and tree A queued
- **WHEN** an attached entry for tree C arrives after A, and a seat frees
- **THEN** A takes the seat, and C is refused with exit 75 naming the holders

#### Scenario: the same tree is queued once {#deployment/FR-533/S3}
- **GIVEN** tree A queued as run R
- **WHEN** A is sent with `--detach` twice more
- **THEN** both entries print `lane-gate: run R of demo queued 1`, and the queue holds one entry for A

#### Scenario: a load over the ceiling queues too {#deployment/FR-533/S4}
- **GIVEN** a free seat and a five-minute load of 58 against a ceiling of 48
- **WHEN** tree A is sent with `--detach`
- **THEN** the entry prints `queued 1` and exits 0, and A starts once the load is under 48

### Requirement: `deployment/FR-534` - a queued lane-gate run is shown, can be cancelled and is bounded

The state line of `deployment/FR-483` SHALL read `queued N` for a queued
run, N being its current place. `lagrange-lane-gate REPO attach ID` on a
queued run SHALL print that line each time the place changes, and then
follow the run as it does now.

`lagrange-lane-gate REPO cancel ID` SHALL remove a queued run from the
queue, write `exit 130` and the state `cancelled` to its directory, and exit
0. On a running run it SHALL stop it as the wall time of
`deployment/FR-448` does.

A run queued longer than `LANE_GATE_MAX_QUEUE_S` (3600 when unset, from
`lane-gate-<repo>.env`) SHALL leave the queue with `exit 75` and the state
`expired`, naming the holders it waited on.

`lagrange-lane-gate REPO heavy status` SHALL list REPO's queued runs, each
with its id, tree, gate, place and age.

#### Scenario: status and attach show the place {#deployment/FR-534/S1}
- **GIVEN** trees A and B queued as R1 and R2 behind held seats
- **WHEN** `status R2` is asked, then R1 takes a seat, then `status R2` is asked again
- **THEN** it prints `queued 2`, then `queued 1`, each time exiting 0

#### Scenario: a cancel removes a queued run {#deployment/FR-534/S2}
- **GIVEN** R1 and R2 queued
- **WHEN** `cancel R1` is run
- **THEN** it exits 0, `status R1` prints `cancelled`, R2 prints `queued 1`, and R1 never starts

#### Scenario: an old queued run expires {#deployment/FR-534/S3}
- **GIVEN** `LANE_GATE_MAX_QUEUE_S=2` and R1 queued behind seats held for 5 s
- **WHEN** 3 s pass
- **THEN** R1 leaves the queue with exit 75 and the state `expired`, naming the holders, and `attach R1` exits 75

### Requirement: `deployment/FR-535` - a gate VM outside every unit is named and ended

On a host with lane-gate seats, each lane-gate entry and each
`lagrange-lane-gate REPO heavy status` SHALL look for strays. A stray is a
VM of the gate account with all of these true:
- It runs `mix` with a gate or test task (`precommit`, `prepush`,
  `gatehouse.step` or `test`).
- It belongs to no lane-gate, prepush, heavy-run or loop unit.
- Its parent process is PID 1, so whatever started it is gone.

`heavy status` SHALL list each stray with its PID, working directory, age
and CPU share. A stray older than `LANE_GATE_MAX_S_HEAVY` SHALL be sent
TERM, and KILL 30 s later if it is still running. A line naming its PID,
directory and age SHALL be written to the lane gate's log.

A VM whose starter is still alive SHALL NOT be touched, whatever its age.

#### Scenario: an old stray is named and ended {#deployment/FR-535/S1}
- **GIVEN** `LANE_GATE_MAX_S_HEAVY=2` and a fixture `mix precommit` VM of the account, outside every unit, whose parent is PID 1 and which is 3 s old
- **WHEN** `heavy status` runs and then an entry starts
- **THEN** status lists it with its directory and age, the entry ends it with TERM, and the log holds a line naming it

#### Scenario: a VM whose starter is alive is left alone {#deployment/FR-535/S2}
- **GIVEN** the VM of S1, but with its starting shell still alive
- **WHEN** an entry starts
- **THEN** the VM keeps running, and status lists it as outside every unit with its starter's PID
