## MODIFIED Requirements

### Requirement: `deployment/FR-534` - a queued lane-gate run is shown, can be cancelled and is bounded

The state line of `deployment/FR-483` SHALL read `queued N` for a queued
run, N being its current place. `lagrange-lane-gate REPO attach ID` on a
queued run SHALL print that line each time the place changes, and then
follow the run as it does now.

`lagrange-lane-gate REPO cancel ID` SHALL remove a queued run from the
queue, write `exit 130` and the state `cancelled` to its directory, and exit
0. On a running run it SHALL stop it as the wall time of
`deployment/FR-448` does.

A queued run that no client asked for within `LANE_GATE_MAX_QUEUE_S` (3600
when unset, from `lane-gate-<repo>.env`) SHALL leave the queue with `exit 75`
and the state `expired`, naming the holders it waited on. A live client
attached to the run, a `status ID` and a second detach of its gate and tree
each ask for it; an attach whose client is gone SHALL end and ask no more. A
run that is asked for SHALL keep its place whatever its age.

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
- **GIVEN** `LANE_GATE_MAX_QUEUE_S=2` and R1 queued behind seats held for 5 s, with no client that asks for it
- **WHEN** 3 s pass
- **THEN** R1 leaves the queue with exit 75 and the state `expired`, naming the holders, and `attach R1` exits 75

#### Scenario: a run a client waits on keeps its place {#deployment/FR-534/S4}
- **GIVEN** `LANE_GATE_MAX_QUEUE_S=3`, R1 queued with a client attached and R2 queued behind it, sent again every 1.5 s and then attached to
- **WHEN** a seat frees after 6 s
- **THEN** R1 takes the seat and its client exits as it does, and R2 kept its place and runs after it

## ADDED Requirements

### Requirement: `deployment/FR-12314` - a fault before a run has its seat is no verdict

An entry of `lagrange-lane-gate` for a gate that its own fault ends before it took or joined a seat SHALL exit 75, never 1, and SHALL say that nothing ran. The length of the queue SHALL end no entry. `lagrange-lane-run` SHALL take an exit 1 of a host that named no seat as a host that does not answer, so it asks again within its wait and never exits 1 for it.

#### Scenario: a long queue ends no entry {#deployment/FR-12314/S1}
- **GIVEN** a tree queued as R1, and 20 later runs whose gates together are longer than a pipe holds
- **WHEN** the tree is sent again
- **THEN** the call exits 0 with R1 and its place, and no broken pipe is reported

#### Scenario: a fault before the seat is a retry {#deployment/FR-12314/S2}
- **GIVEN** held seats and a queue directory that cannot be made
- **WHEN** a tree is sent with `--detach`
- **THEN** the call exits 75, says that nothing ran, and no gate ran

#### Scenario: the client takes an exit 1 without a seat for no answer {#deployment/FR-12314/S3}
- **GIVEN** a host that answers 1 and names no seat
- **WHEN** `lagrange-lane-run` runs without a wait, and with one while the host's second answer is 0
- **THEN** the first exits 255 and says that nothing ran, and the second asks again and exits 0
