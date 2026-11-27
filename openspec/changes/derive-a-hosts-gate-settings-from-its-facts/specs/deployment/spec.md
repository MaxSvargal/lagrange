## ADDED Requirements

### Requirement: `deployment/FR-1591` - the converge derives a host's gate capacity from its facts

Before the lane-gate and heavy-queue tasks, the `loop_host` role SHALL read the host's vCPUs, `MemTotal` and the stolen
share of two `/proc/stat` readings taken 10 s apart (0 under 5%), also in check mode, and SHALL derive each of these
knobs the inventory leaves unset or empty: `lagrange_loop_effective_cores` as the vCPUs times one less the stolen share,
rounded down, at least 1; `lagrange_loop_lane_gate_seats` as min(cores div 6, runs memory div the light peak) div the
lane-gate repositories, clamped to 2 to 8; `lagrange_loop_lane_gate_floor` as max(4, cores div 8);
`lagrange_loop_heavy_runs` as runs memory div the heavy peak, clamped to 1 to 4; and the run and app slice ceilings of
`deployment/FR-1588` for the host's kind, where the runs memory is `MemTotal` times the runs slice's `MemoryHigh` share.
A knob the inventory sets SHALL be used as set.

#### Scenario: the 64 vCPU check host derives its knobs {#deployment/FR-1591/S1}
- **GIVEN** a fixture check host with 64 vCPUs, `MemTotal` 67108864 kB, two `/proc/stat` readings whose steal is 34% of the non-idle ticks, two lane-gate repositories and no knob set
- **WHEN** the play renders the env files
- **THEN** each lane-gate env file holds `LANE_GATE_SEATS=3` and `LANE_GATE_FLOOR=5`, each prepush env file `PREPUSH_HEAVY_RUNS=4`, and `lagrange-runs.slice` `MemoryHigh=65%`

#### Scenario: a small idle host keeps the floor values {#deployment/FR-1591/S2}
- **GIVEN** a fixture loop host with 8 vCPUs, 16 GB, 1% steal and one repository
- **WHEN** the play renders the env files
- **THEN** they hold `LANE_GATE_SEATS=2`, `LANE_GATE_FLOOR=4` and `PREPUSH_HEAVY_RUNS=1`

#### Scenario: a set knob wins {#deployment/FR-1591/S3}
- **GIVEN** the host of S1 with `lagrange_loop_lane_gate_seats: 6` in its inventory
- **WHEN** the play renders the env files
- **THEN** they hold `LANE_GATE_SEATS=6` and the other derived values of S1

### Requirement: `deployment/FR-1592` - the check converge names every derived value and its source

`mix host.converge --check` SHALL print, for each knob of `deployment/FR-1591`, one line `NAME=VALUE (derived from V
vCPUs, M MB, S% stolen)` or `NAME=VALUE (set)`, and SHALL change nothing on the host.

#### Scenario: the check run lists derived and set values {#deployment/FR-1592/S1}
- **GIVEN** the fixture host of `deployment/FR-1591/S3`
- **WHEN** the role runs in check mode
- **THEN** its output holds `lagrange_loop_lane_gate_seats=6 (set)` and `lagrange_loop_lane_gate_floor=5 (derived from 64 vCPUs, 65536 MB, 34% stolen)`, and no file on the host changed
