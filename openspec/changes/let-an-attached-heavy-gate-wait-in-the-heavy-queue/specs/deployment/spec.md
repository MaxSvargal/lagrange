## ADDED Requirements

### Requirement: `deployment/FR-560` - an attached heavy gate waits in the heavy queue instead of being refused for load

For a `prepush` or `step:NAME` claim attached to its client (no `--detach`),
`lagrange-lane-gate REPO GATE < BUNDLE` SHALL NOT refuse the claim because
the five-minute load is at or over the ceiling; this replaces, for such a
claim, the door comparison of `deployment/FR-449` and `testing/FR-1348`. It
SHALL take a seat under the seat rules that stand (every seat held, and the
light seat of `deployment/FR-527`, still exit 75), print the line
`lagrange-lane-gate: load L at or over the ceiling C of N cores; the run waits
in the heavy queue`, and run the gate inside `mix gatehouse.heavy`, whose
queue admits it under the ceiling (`testing/FR-1348`, `testing/FR-1408`). `mix gatehouse.heavy` SHALL print `heavy run ID: running`
on stderr when its queue admits the run, and the wall time of
`deployment/FR-448` SHALL count from that line. A run still queued after `LANE_GATE_LOAD_WAIT_S` seconds (default
7200) SHALL end with exit 75, free its seat and print `lagrange-lane-gate:
waited S s in the heavy queue on the load; the host is busy`.
`LANE_GATE_LOAD_WAIT_S=0` SHALL keep the door refusal of `deployment/FR-449`.
A detached claim and a light claim SHALL keep today's rules.

#### Scenario: an attached prepush over the ceiling waits and runs {#deployment/FR-560/S1}
- **GIVEN** a lane-gate row of 32 cores with `LANE_GATE_LOAD_PER_CPU=1`, a free seat, and `LAGRANGE_LANE_GATE_LOADAVG` reading a five-minute load of 41.77 that falls to 20 after the claim
- **WHEN** a client runs `lagrange-lane-gate REPO prepush < BUNDLE` attached
- **THEN** the output holds the line `the run waits in the heavy queue`, then `heavy run ID: queued`, the gate runs once the load is under the ceiling, and the entry exits with the gate's status, never 75

#### Scenario: the wait is bounded {#deployment/FR-560/S2}
- **GIVEN** the row of S1 with `LANE_GATE_LOAD_WAIT_S=5` and a load that stays at 41.77
- **WHEN** a client runs the attached prepush
- **THEN** the entry exits 75 within 5 s plus one poll, prints `waited 5 s in the heavy queue on the load`, and the seat's lock is gone

#### Scenario: the seat rules still refuse {#deployment/FR-560/S3}
- **GIVEN** a row of 2 seats, one held by a heavy gate, and a load over the ceiling
- **WHEN** a client runs an attached prepush
- **THEN** the entry exits 75 with the line naming the heavy holder (`deployment/FR-527`), and no seat is taken

#### Scenario: the switch keeps the door refusal {#deployment/FR-560/S4}
- **GIVEN** the row of S1 with `LANE_GATE_LOAD_WAIT_S=0`
- **WHEN** a client runs the attached prepush
- **THEN** the entry exits 75 with `at or over the ceiling 32 of 32 cores; the host is busy` and takes no seat

#### Scenario: the queue names the admission {#deployment/FR-560/S6}
- **GIVEN** a heavy queue with one free seat and a load under the ceiling
- **WHEN** `mix gatehouse.heavy -- CMD` enqueues a run that the queue admits
- **THEN** stderr holds `heavy run ID: queued` and then `heavy run ID: running` with the same ID, before any output of CMD

#### Scenario: a detached prepush keeps the door refusal {#deployment/FR-560/S5}
- **GIVEN** the row of S1
- **WHEN** a client runs `lagrange-lane-gate REPO prepush --detach < BUNDLE`
- **THEN** the entry exits 75 at the door as `deployment/FR-449` says
