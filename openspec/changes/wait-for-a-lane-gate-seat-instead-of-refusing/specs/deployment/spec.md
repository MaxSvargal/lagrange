## ADDED Requirements

### Requirement: `deployment/FR-1612` - an attached lane-gate claim with --wait waits for a seat instead of exit 75

`lagrange-lane-gate REPO GATE --wait < BUNDLE`, attached, for any GATE, SHALL NOT
exit 75 because the idle core floor is not met, every seat is held, heavy gates
hold all but the light seat, an aged heavy run holds new precommits back, or
detached runs of REPO are queued ahead. It SHALL enter REPO's seat queue as a
detached claim does, in arrival order, stay attached, print
`lagrange-lane-gate: run ID of REPO queued P: REASON` when it enters the queue
and again at most every 60 s when P or REASON changes, and run on a seat when
the queue admits it, ending with the gate's status. A claim still queued after
`LANE_GATE_MAX_QUEUE_S` seconds SHALL leave the queue and exit 75 with the line
`lagrange-lane-gate: run ID of REPO waited S s in the queue for a seat;
expired: REASON`. A queued claim whose client hangs up SHALL leave the queue.
An attached claim without `--wait` SHALL keep exit 75 (`deployment/FR-533`), and
the heavy queue wait of `deployment/FR-560` SHALL stay as it is.

#### Scenario: a precommit below the floor waits and runs {#deployment/FR-1612/S1}
- **GIVEN** a lane-gate row of 16 cores with a floor of 8 and `LAGRANGE_LANE_GATE_LOADAVG` reading a one-minute load of 15 that falls to 1 after the claim
- **WHEN** a client runs `lagrange-lane-gate REPO precommit --wait < BUNDLE` attached
- **THEN** the output holds `queued 1: 1 idle cores of 16, below the floor of 8`, the gate runs once the load falls, and the entry exits with the gate's status, never 75

#### Scenario: a claim behind a held seat and a detached run takes its turn {#deployment/FR-1612/S2}
- **GIVEN** a row of 1 seat held by a live run and one detached run queued for it
- **WHEN** a client runs an attached precommit with `--wait`, and the seat frees
- **THEN** the claim prints `queued 2`, the detached run takes the seat first, and the attached claim runs after it and exits with its gate's status

#### Scenario: the wait is bounded {#deployment/FR-1612/S3}
- **GIVEN** the row of S2 with `LANE_GATE_MAX_QUEUE_S=5` and the seat never freed
- **WHEN** a client runs an attached precommit with `--wait`
- **THEN** the entry exits 75 within 5 s plus one poll, prints `waited 5 s in the queue for a seat; expired`, and its queue entry is gone

#### Scenario: without --wait the claim keeps exit 75 {#deployment/FR-1612/S4}
- **GIVEN** the row of S1
- **WHEN** a client runs `lagrange-lane-gate REPO precommit < BUNDLE` attached, with no `--wait`
- **THEN** the entry exits 75 with `below the floor of 8` and leaves no queue entry
