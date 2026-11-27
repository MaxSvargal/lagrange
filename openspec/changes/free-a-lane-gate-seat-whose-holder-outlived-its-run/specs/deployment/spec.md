## ADDED Requirements

### Requirement: `deployment/FR-1605` - each lane-gate claim frees every stale holder, with a free seat beside it or not

Every lane-gate claim, and every retry of a queued detached run, SHALL judge each held seat of its repository and free
each one whose live holder is stale. That SHALL happen before it joins a run, counts the queue or computes a refusal,
whether or not another seat is free. A holder SHALL be stale once its start lies further back than its recorded bound
plus `LANE_GATE_GRACE_S`. The bound SHALL be the wall time of its gate, plus `LANE_GATE_LOAD_WAIT_S` for a run that may
wait in the heavy queue, and for a lock with no recorded bound, its gate's wall time. A holder whose recorded session
is gone, with parent pid 1 and no live attached client, SHALL get the orphan mark from the first claim that sees it.
It SHALL then be stale once `LANE_GATE_ORPHAN_S` has passed since that mark.

#### Scenario: a precommit step's holder past its wall time is freed while another seat is free {#deployment/FR-1605/S1}
- **GIVEN** two seats, seat 1 held by a live holder of `precommit-step:affected` started 1000 s ago, a precommit wall
  time of 100 s and a grace of 300 s, and seat 2 free
- **WHEN** a bundle claims a seat
- **THEN** seat 1's holder gets SIGTERM and the bundle runs on seat 1

#### Scenario: a holder whose session is gone is freed after the orphan time {#deployment/FR-1605/S2}
- **GIVEN** seat 1 held by a live holder with parent pid 1 whose recorded session is a dead pid, an orphan time of 1 s,
  and seat 2 free
- **WHEN** a bundle claims a seat, and another claims one 2 s after the first ended
- **THEN** the first runs on seat 2 and leaves seat 1 with an orphan mark, and the second sends seat 1's holder SIGTERM
  and runs on seat 1

#### Scenario: a holder is judged by the bound it recorded {#deployment/FR-1605/S3}
- **GIVEN** seat 1 held by a live holder of `step:affected` started 1000 s ago that recorded a bound of 5000 s, a heavy
  wall time of 100 s, and seat 2 held by a live precommit
- **WHEN** a bundle claims a seat
- **THEN** it exits 75 naming both seats as busy and seat 1's holder gets no signal

### Requirement: `deployment/FR-1606` - a lane-gate holder whose run ended exits within the grace

When the unit's command of a lane-gate run has written its exit to the seat's lock and the entry still runs
`LANE_GATE_GRACE_S` later, the entry SHALL end with that exit and append
`lane-gate: seat N of REPO ended after its run exited C` to the run log. The entry's wait for `systemd-run` in its end
SHALL last at most `LANE_GATE_GRACE_S` and then SHALL kill it. The entry's copier and watchdog SHALL end at their next
poll once the entry is gone.

#### Scenario: a run's recorded exit ends its holder though systemd-run never returns {#deployment/FR-1606/S1}
- **GIVEN** a precommit with no wall time and a grace of 1 s whose gate exits 3, and a `systemd-run` that ignores
  SIGTERM and never returns once its command ended
- **WHEN** the gate ends
- **THEN** the client gets exit 3, the run log ends with `lane-gate: seat 1 of demo ended after its run exited 3`,
  `systemd-run` is gone, the lock is gone and the clone is back at the base

#### Scenario: a holder over its wall time ends with 124 though systemd-run ignores SIGTERM {#deployment/FR-1606/S2}
- **GIVEN** a precommit with a wall time of 2 s and a grace of 1 s whose gate sleeps 60 s, and a `systemd-run` that
  ignores SIGTERM
- **WHEN** the run reaches its wall time
- **THEN** the client gets exit 124, the run log ends with the wall time line, `systemd-run` is gone and the lock is gone
