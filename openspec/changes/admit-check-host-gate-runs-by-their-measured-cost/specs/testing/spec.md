## ADDED Requirements

### Requirement: `testing/FR-1571` - the check host admits a gate run by the measured cost of the runs it holds

Before a run of `lagrange-lane-gate REPO GATE` takes a seat, the script
SHALL compute the run's cost as the median of `cpu_s / wall_s` over the
last five finished runs of the same repository and gate on the host, or,
with no such run, the largest cost measured for the repository, and SHALL
admit it only when that cost plus the costs of the runs it already
admitted is at most the host's effective cores times
`LANE_GATE_COST_PER_CPU` (default 1.0). A run not admitted SHALL wait in
the heavy queue, printing its place, its cost and the cores in use, as the
load wait of `deployment/FR-560` does. Each finished run SHALL record its
`cpu_s` and `wall_s`. The existing load ceiling SHALL still apply.

#### Scenario: a run that does not fit waits {#testing/FR-1571/S1}
- **GIVEN** a fixture host of 32 effective cores, two admitted runs of cost 12 and 14, and a history whose median cost for the new run is 10
- **WHEN** the gate script claims a seat for the new run
- **THEN** it does not start the run, prints its place, cost 10 and 26 cores in use, and waits in the heavy queue

#### Scenario: a run that fits starts at a calm load {#testing/FR-1571/S2}
- **GIVEN** the same host with one admitted run of cost 12 and a five-minute load of 5
- **WHEN** the gate script claims a seat for the run of cost 10
- **THEN** it starts the run and records its admission

#### Scenario: a run with no history counts as the largest cost {#testing/FR-1571/S3}
- **GIVEN** a repository whose largest measured cost is 20, no history for the new run's gate, and 14 cores in use
- **WHEN** the gate script claims a seat
- **THEN** it waits, printing cost 20

### Requirement: `testing/FR-1572` - a wall that meets pending alone reruns or an overloaded host ends in overload, not red

The alone reruns of `testing/FR-1006` SHALL run under their own budget,
`GATEHOUSE_ALONE_WALL_S` (default 900 s), not counted in the suite's
wall. When a lane gate run reaches its wall while alone reruns are pending
or running, or while its last load sample is over the host's ceiling, it
SHALL end with exit 75 and the verdict `overload`, naming the pending
reruns and the load, and SHALL NOT end with exit 124. A test that fails
in an alone rerun inside its budget SHALL still fail the run.

#### Scenario: a wall during alone reruns is an overload {#testing/FR-1572/S1}
- **GIVEN** a fixture gate run whose suite ends with two failed property tests and whose wall arrives during their first alone rerun
- **WHEN** the run reaches its wall
- **THEN** it exits 75, its verdict is `overload` naming both test files, and no exit 124 is recorded

#### Scenario: a test that fails alone is still red {#testing/FR-1572/S2}
- **GIVEN** a fixture run whose failed test fails in its first alone rerun within `GATEHOUSE_ALONE_WALL_S`
- **WHEN** the run ends
- **THEN** its verdict is failed with `fails alone`, not `overload`
