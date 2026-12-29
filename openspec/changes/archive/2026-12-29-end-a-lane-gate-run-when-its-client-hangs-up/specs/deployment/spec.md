## ADDED Requirements

### Requirement: `deployment/FR-446` - a lane-gate run ends when its last client hangs up

`lagrange-lane-gate REPO [GATE] < BUNDLE` (`deployment/FR-370`,
`deployment/FR-422`) SHALL record, as it takes a seat, the process of the
SSH session that started it (its nearest ancestor named `sshd` or
`sshd-session`, else its parent). It SHALL count its client as gone once
that process has exited or the entry no longer descends from it, or once a
write of the run's output to its standard output fails. The unit's output
SHALL go to the seat's run log, never to the client's descriptor, and the
entry SHALL copy the log to its standard output, so a dead or blocked client
neither holds nor stops the unit's writes.

Once no client of the run is attached (`deployment/FR-447`) for
`LANE_GATE_ORPHAN_S` seconds (300 when unset, 0 at once), checked every
`LANE_GATE_POLL_S` seconds (5 when unset), the entry SHALL stop the seat's
unit, restore the clone as on any end, release the seat, append
`lane-gate: seat N of REPO stopped, its client is gone` to the run log and
exit 129. The run log of a seat's last run SHALL stay in the logs directory
after the seat is released.

A claim SHALL free a seat whose holder is alive but has had no client for
longer than `LANE_GATE_ORPHAN_S` by its lock's record, and a seat whose
holder recorded no session process and has parent pid 1. It SHALL free a
live holder's seat by ending the holder with SIGTERM, so the holder's own
end stops the unit, restores the clone and removes the lock, and only when
the lock is still there after `LANE_GATE_GRACE_S` (`deployment/FR-448`)
stop the unit and remove the lock itself.

#### Scenario: the client goes mid-run {#deployment/FR-446/S1}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, `LANE_GATE_POLL_S=1` and a precommit on seat 1 whose gate prints a line and then runs for 60 s
- **WHEN** the process that started the entry is killed after the first line
- **THEN** within 3 s the seat's unit is stopped, the entry exits 129, the seat's lock is gone, the clone is at the bundle's base, the seat's last run log ends with the hangup line, and the next bundle takes seat 1

#### Scenario: a rerun inside the orphan time keeps the run {#deployment/FR-446/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=10` and a run of tree T whose client was killed
- **WHEN** a bundle of T for the same gate arrives 2 s later
- **THEN** the unit is not stopped, the new client attaches to the run and exits with its status, and with no new client after 10 s a run is stopped as in S1

#### Scenario: a held seat with no client is freed {#deployment/FR-446/S3}
- **GIVEN** seat 1's lock naming a live process that traps SIGTERM and recorded as without a client since longer than `LANE_GATE_ORPHAN_S`, and seat 2 held by a live holder with a live session process
- **WHEN** a bundle of another tree arrives
- **THEN** seat 1's holder receives SIGTERM, the tree runs on seat 1 once its lock is gone, and seat 2's holder receives no signal

### Requirement: `deployment/FR-447` - a claim of a tree already running joins its run

A bundle whose tree (`HEAD^{tree}` of its commit) and gate equal those of a
run that holds a seat of the same repository SHALL attach to that run
instead of taking a seat, refusing with 75 or starting a unit, whether or
not a seat is free. The attached entry SHALL print
`lane-gate: seat N of REPO runs tree TREE in lagrange-runs.slice as UNIT, attached`,
copy the run's log from its start to its standard output, and exit with
the run's exit, 129 or 124 included. Each attached entry SHALL count as a
client of the run for `deployment/FR-446`, and ends alone, leaving the run,
when its own client goes. A bundle of the same tree for another gate SHALL
be claimed as any other bundle.

#### Scenario: the same tree with every seat held {#deployment/FR-447/S1}
- **GIVEN** seat 1 running a precommit of tree T and seat 2 held by tree U
- **WHEN** a bundle of T arrives for `precommit`
- **THEN** it prints the attached seat line for seat 1, prints the run's output from its first line, exits with the run's status, and no second unit and no third lock exist

#### Scenario: the first client goes, the attached one stays {#deployment/FR-447/S2}
- **GIVEN** `LANE_GATE_ORPHAN_S=0`, a run of tree T on seat 1 and a second client attached to it
- **WHEN** the first client is killed and the run then ends with status 3
- **THEN** the unit is not stopped, and the attached entry exits 3

#### Scenario: another gate does not attach {#deployment/FR-447/S3}
- **GIVEN** seat 1 running a precommit of tree T and seat 2 free
- **WHEN** a bundle of T arrives for `prepush`
- **THEN** it takes seat 2 and starts its own unit

### Requirement: `deployment/FR-448` - a lane-gate run has a wall time

The `loop_host` role SHALL write `LANE_GATE_MAX_S_PRECOMMIT` and
`LANE_GATE_MAX_S_HEAVY` into `lane-gate-REPO.env` from
`lagrange_loop_lane_gate_max_seconds` (`precommit:` and `heavy:`), and the
entry SHALL read the second for `prepush` and `step:NAME`. A run still
going at its wall time SHALL be stopped, the clone restored and the seat
released, and the entry SHALL append and print
`lane-gate: seat N of REPO ran over its wall time of S s; stopped` and
exit 124. The unit SHALL carry `RuntimeMaxSec` of the wall time plus
`LANE_GATE_GRACE_S` (300 when unset), and a claim SHALL free a seat, as
`deployment/FR-446` frees a live holder's, whose run started longer ago
than the wall time plus that grace. A wall time of 0 SHALL turn the limit
off.

#### Scenario: a run over its wall time is stopped {#deployment/FR-448/S1}
- **GIVEN** `LANE_GATE_MAX_S_PRECOMMIT=2` and a precommit whose gate runs for 60 s
- **WHEN** the entry runs it
- **THEN** within 4 s it prints the wall-time line, exits 124, the unit was started with `RuntimeMaxSec=302`, the lock is gone and the clone is at the base

#### Scenario: the role writes the wall times once {#deployment/FR-448/S2}
- **GIVEN** a loop host row with lane-gate seats and `lagrange_loop_lane_gate_max_seconds` unset
- **WHEN** the role converges twice
- **THEN** `lane-gate-REPO.env` holds both wall times from the role's defaults and the orphan time, and the second converge reports no change

#### Scenario: a seat held past its wall time is freed {#deployment/FR-448/S3}
- **GIVEN** seat 1's lock naming a live holder with a live session process and a start older than its wall time plus the grace, and seat 2 held
- **WHEN** a bundle of another tree arrives
- **THEN** seat 1's holder receives SIGTERM and the tree runs on seat 1 once its lock is gone
