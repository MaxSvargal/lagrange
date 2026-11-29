## ADDED Requirements

### Requirement: `deployment/FR-560` - an attached heavy gate that asks to wait waits in the heavy queue instead of being refused for load

For a `prepush` or `step:NAME` claim attached to its client that passes
`--wait`, `lagrange-lane-gate REPO GATE --wait < BUNDLE` SHALL NOT refuse the
claim because the five-minute load is at or over the ceiling; this replaces,
for such a claim, the door comparison of `deployment/FR-449` and
`testing/FR-1348`. It SHALL take a seat under the seat rules that stand
(every seat held, and the light seat of `deployment/FR-527`, still exit 75),
print the line `lagrange-lane-gate: load L at or over the ceiling C of N
cores; the run waits in the heavy queue`, and run the gate inside `mix
gatehouse.heavy`, whose queue admits it under the ceiling (`testing/FR-1348`,
`testing/FR-1408`). `mix gatehouse.heavy` SHALL print `heavy run ID: running`
on stderr when its queue admits the run, and the wall time of
`deployment/FR-448` SHALL count from that line. A run still queued after
`LANE_GATE_LOAD_WAIT_S` seconds (default 7200) SHALL end with exit 75, free
its seat and print `lagrange-lane-gate: waited S s in the heavy queue on the
load; the host is busy`. An attached claim without `--wait`, a detached claim
and a light claim SHALL keep today's rules (`deployment/FR-533`).

#### Scenario: an attached prepush over the ceiling waits and runs {#deployment/FR-560/S1}
- **GIVEN** a lane-gate row of 32 cores with `LANE_GATE_LOAD_PER_CPU=1`, a free seat, and `LAGRANGE_LANE_GATE_LOADAVG` reading a five-minute load of 41.77 that falls to 20 after the claim
- **WHEN** a client runs `lagrange-lane-gate REPO prepush --wait < BUNDLE` attached
- **THEN** the output holds the line `the run waits in the heavy queue`, then `heavy run ID: queued`, the gate runs once the load is under the ceiling, and the entry exits with the gate's status, never 75

#### Scenario: the wait is bounded {#deployment/FR-560/S2}
- **GIVEN** the row of S1 with `LANE_GATE_LOAD_WAIT_S=5` and a load that stays at 41.77
- **WHEN** a client runs the attached prepush with `--wait`
- **THEN** the entry exits 75 within 5 s plus one poll, prints `waited 5 s in the heavy queue on the load`, and the seat's lock is gone

#### Scenario: the seat rules still refuse {#deployment/FR-560/S3}
- **GIVEN** a row of 2 seats, one held by a heavy gate, and a load over the ceiling
- **WHEN** a client runs an attached prepush with `--wait`
- **THEN** the entry exits 75 with the line naming the heavy holder (`deployment/FR-527`), and no seat is taken

#### Scenario: without --wait the router keeps its refusal {#deployment/FR-560/S4}
- **GIVEN** the row of S1
- **WHEN** a client runs `lagrange-lane-gate REPO prepush < BUNDLE` attached, with no `--wait`
- **THEN** the entry exits 75 with `at or over the ceiling 32 of 32 cores; the host is busy` and takes no seat

#### Scenario: the queue names the admission {#deployment/FR-560/S5}
- **GIVEN** a heavy queue with one free seat and a load under the ceiling
- **WHEN** `mix gatehouse.heavy -- CMD` enqueues a run that the queue admits
- **THEN** stderr holds `heavy run ID: queued` and then `heavy run ID: running` with the same ID, before any output of CMD

### Requirement: `deployment/FR-561` - stopping a lane-gate run stops its heavy run, and a heavy run whose lane-gate run has ended is reaped

The entry SHALL record in the seat's lock the id of the heavy run its gate
enqueued, read from the run log line `heavy run ID: queued`. When the entry
ends a run whose unit it had to stop (the wall time of `deployment/FR-448`, a
gone client or hang-up of `deployment/FR-446`, or a signal), it SHALL, before
it removes the seat's lock, cancel that heavy run through the queue (`mix
gatehouse.heavy cancel ID --note "lane-gate seat N of REPO stopped: REASON"`,
bounded by 60 s), then stop the user unit `gatehouse-heavy-ID` if it is still
active, and append `lane-gate: seat N of REPO stopped heavy run ID` to the run
log. When the next run takes that seat, no process of the stopped run SHALL
hold the clone's build lock. At each claim the entry SHALL reap every active
`gatehouse-heavy-*` unit of the account whose environment's `LANE_GATE_EXIT`
names a seat lock of REPO that no longer exists, or that is now held by a run
recording another heavy id, in the same way, with the note `its lane-gate run
has ended` and a line in the lane gate log. A heavy unit with no
`LANE_GATE_EXIT`, or whose seat lock is live and records its id or no id yet,
SHALL NOT be touched. A run that ended by itself SHALL cancel nothing.
`LANE_GATE_STOP_HEAVY=0` SHALL keep today's end.

#### Scenario: a run stopped at its wall time leaves no heavy run {#deployment/FR-561/S1}
- **GIVEN** a seat whose gate's fake `mix gatehouse.heavy` prints `heavy run H1: queued` and leaves a fake `gatehouse-heavy-H1` unit active and holding a lock file in the clone's `_build`, and `LANE_GATE_MAX_S_HEAVY=2`
- **WHEN** a client runs an attached prepush and the wall time passes
- **THEN** the entry exits 124, the fake queue received `cancel H1` with a note naming the wall time, the unit `gatehouse-heavy-H1` is inactive, the run log ends with `stopped heavy run H1`, and the next prepush on that seat prints no `Waiting for lock on the build directory`

#### Scenario: a gone client stops the heavy run too {#deployment/FR-561/S2}
- **GIVEN** the seat of S1 with no wall time and `LANE_GATE_ORPHAN_S=0`
- **WHEN** the client's session ends while the heavy run H1 is active
- **THEN** the entry exits 129, H1 is cancelled with a note naming the gone client, and its unit is inactive before the seat's lock is removed

#### Scenario: a heavy unit left by an ended run is reaped at the next claim {#deployment/FR-561/S3}
- **GIVEN** an active fake unit `gatehouse-heavy-H2` whose `LANE_GATE_EXIT` names the lock of seat 1, seat 1 with no lock, and an active fake unit `gatehouse-heavy-H3` whose `LANE_GATE_EXIT` names the live lock of seat 2 recording H3
- **WHEN** a bundle arrives for the repository
- **THEN** H2 is cancelled with the note `its lane-gate run has ended` and its unit is stopped, the lane gate log names H2, and H3 is untouched

#### Scenario: heavy runs outside the lane gate are never reaped {#deployment/FR-561/S4}
- **GIVEN** an active fake unit `gatehouse-heavy-H4` with no `LANE_GATE_EXIT`, as a loop host prepush starts
- **WHEN** a bundle arrives
- **THEN** H4 receives no cancel and no stop

#### Scenario: a run that ends by itself cancels nothing {#deployment/FR-561/S5}
- **GIVEN** the seat of S1 whose fake gate exits 0 after its heavy run ended
- **WHEN** the run ends
- **THEN** the fake queue received no `cancel`, and no unit stop was issued for `gatehouse-heavy-H1`
