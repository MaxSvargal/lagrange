## ADDED Requirements

### Requirement: `deployment/FR-513` - a lane-gate step has its own wall time

The `loop_host` role SHALL write `LANE_GATE_MAX_S_STEP` into
`lane-gate-REPO.env` from `lagrange_loop_lane_gate_max_seconds` (`step:`,
1800 when unset), beside the precommit and heavy wall times of
`deployment/FR-448`. The lane-gate entry SHALL apply `LANE_GATE_MAX_S_STEP`
to a `step:NAME` run and `LANE_GATE_MAX_S_HEAVY` to a `prepush` only. A
step run at its wall time SHALL be stopped, its clone restored and its seat
released as `deployment/FR-448` says, with the line naming `step:NAME`, and
the entry SHALL exit 124. The unit's `RuntimeMaxSec` and the claim that
frees an overdue seat SHALL use the step's wall time for a step. A wall
time of 0 SHALL turn the limit off. A second converge SHALL change nothing.

#### Scenario: a step over its wall time is stopped {#deployment/FR-513/S1}
- **GIVEN** `LANE_GATE_MAX_S_STEP=2`, `LANE_GATE_MAX_S_HEAVY=600` and a `step:package_surface` whose gate runs for 60 s
- **WHEN** the entry runs it
- **THEN** within 4 s it prints `lane-gate: seat 1 of REPO ran over its wall time of 2 s (step:package_surface); stopped`, exits 124, the unit was started with `RuntimeMaxSec=302`, the lock is gone and the clone is at the base

#### Scenario: a prepush keeps the heavy wall time {#deployment/FR-513/S2}
- **GIVEN** `LANE_GATE_MAX_S_STEP=2`, `LANE_GATE_MAX_S_HEAVY=600` and a prepush whose gate runs for 5 s
- **WHEN** the entry runs it
- **THEN** the prepush ends with its own status, and the unit was started with `RuntimeMaxSec=900`

#### Scenario: the role writes the step wall time once {#deployment/FR-513/S3}
- **GIVEN** a loop host row with lane-gate seats and `lagrange_loop_lane_gate_max_seconds` without `step:`
- **WHEN** the role converges twice
- **THEN** `lane-gate-REPO.env` holds `LANE_GATE_MAX_S_STEP=1800` beside the precommit and heavy wall times, and the second converge reports no change
