## ADDED Requirements

### Requirement: `deployment/FR-574` - an attached whole-suite claim waits in the queue by default and the converge sets the whole-suite seats from the cores

`lagrange-lane-gate REPO prepush < BUNDLE`, attached, SHALL wait in the heavy
queue as `deployment/FR-560` describes without the switch `--wait`, and a
claim that passes `--refuse` SHALL keep exit 75 at the door for the load, as
an attached claim without `--wait` does there. The heavy-run router SHALL pass
`--refuse`. A light claim and a detached claim SHALL keep their rules. The
`loop_host` role SHALL set `GATEHOUSE_HOST_HEAVY_RUNS` in the lane-gate and
heavy-run environments to `max(1, cores div lagrange_loop_whole_suite_cores)`
(default 24), and change nothing on a second converge.

#### Scenario: an attached prepush over the ceiling waits without a switch {#deployment/FR-574/S1}
- **GIVEN** a lane-gate row with `LANE_GATE_LOAD_PER_CPU=1` over a fake loadavg that falls after the claim
- **WHEN** a client runs `lagrange-lane-gate REPO prepush < BUNDLE` attached
- **THEN** the output holds the line that the run waits in the heavy queue and the entry exits with the gate's status, never 75

#### Scenario: the router keeps its refusal {#deployment/FR-574/S2}
- **GIVEN** the row of S1
- **WHEN** a client runs `lagrange-lane-gate REPO prepush --refuse < BUNDLE` attached
- **THEN** the entry exits 75 and takes no seat

#### Scenario: the seats follow the cores {#deployment/FR-574/S3}
- **GIVEN** a loop host of 32 cores and one of 64 cores rendered with the default
- **WHEN** the role renders the environment, twice
- **THEN** it holds `GATEHOUSE_HOST_HEAVY_RUNS=1` and `=2`, and the second render changes nothing
