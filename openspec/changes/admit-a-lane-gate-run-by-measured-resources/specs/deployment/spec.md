## ADDED Requirements

### Requirement: `deployment/FR-9174` - a lane-gate claim is admitted by measured resources

While `/proc/pressure/memory` (or `LAGRANGE_LANE_GATE_MEM_PRESSURE`) and two `cpu` readings of `/proc/stat` (or `LAGRANGE_LANE_GATE_STAT`) are readable, `lagrange-lane-gate` SHALL admit a claim that has a free seat only while: the memory pressure `full avg10` is under `LANE_GATE_MEM_FULL_AVG10` (default 5); `MemAvailable` less `LANE_GATE_MEM_RESERVE_MB` is at least the run's expected peak of `deployment/FR-1586`, with no growth still due counted; and the idle cores less the cores still due to admitted runs are at least the run's weight. The idle cores SHALL be the vCPUs times the idle and iowait share of all ticks between the two readings, steal counted busy. The cores still due SHALL sum, over the live admitted runs of the account's repositories, each one's cost, or its gate's budget weight when its cost is 0, less its unit's CPU seconds over its seconds since admission, at least 0. The weight SHALL be the gate's measured cost (`testing/FR-1571`), else `LANE_GATE_LIGHT_WEIGHT` or `LANE_GATE_HEAVY_WEIGHT`, and for a light gate of class `land` or `main` at most `LANE_GATE_LAND_FLOOR`. On that path the cost reservation, the CPU pressure bound, the idle floor and the load ceiling SHALL NOT apply, and `LANE_GATE_SEATS` and `LANE_GATE_LAND_SEATS` SHALL. A refused claim SHALL end its line with "; the host is busy" and exit 75 or wait as every host refusal does, starting nothing.

#### Scenario: idle cores admit whatever the CPU pressure and the load {#deployment/FR-9174/S1}
- **GIVEN** 64 vCPUs, 32 idle cores between the readings, `full avg10` 0.00, `MemAvailable` 30000 MB, CPU pressure `some avg60` 35.00 and a load of 134
- **WHEN** a precommit is claimed
- **THEN** it runs

#### Scenario: memory pressure at the bound refuses {#deployment/FR-9174/S2}
- **GIVEN** every core idle, `MemAvailable` 60000 MB and `full avg10` 5.00
- **WHEN** a precommit is claimed
- **THEN** it exits 75 with "memory pressure 5.00 at or over the bound 5 (full avg10); the host is busy" and nothing starts

#### Scenario: stolen ticks and the cores still due hold a claim back {#deployment/FR-9174/S3}
- **GIVEN** 64 vCPUs whose ticks between the readings are 35% idle and 35% stolen, and an admitted prepush of cost 20 admitted 100 s ago whose unit used no CPU
- **WHEN** a precommit is claimed
- **THEN** it exits 75 with "22.40 idle cores of 64 vCPUs less 20 still due to admitted runs, under the weight 4 of demo precommit; the host is busy"
- **AND** once that unit has used 1500 CPU seconds, the precommit runs

#### Scenario: a light landing needs only its floor {#deployment/FR-9174/S4}
- **GIVEN** 3 idle cores and `LANE_GATE_LAND_FLOOR` 2
- **WHEN** a lane precommit and then a precommit of `--class land --urgent` are claimed
- **THEN** the lane one exits 75 naming 3.00 idle cores under the weight 4, and the landing runs

#### Scenario: the admission matches its rule on every reading {#deployment/FR-9174/S5}
- **GIVEN** any idle and stolen share, `MemAvailable` from 0 to 30000 MB and `full avg10` from 0.00 to 10.00, no admitted run and no history
- **WHEN** `admission precommit` is asked
- **THEN** it exits 0 exactly when `full avg10` is under 5, `MemAvailable` is at least 10240 MB and the idle cores are at least 4, else 75

### Requirement: `deployment/FR-9175` - the memory pressure bound is a role setting

The `loop_host` role SHALL take `lagrange_loop_lane_gate_mem_full_avg10` (default 5), a number over 0 and at most 100, and SHALL write it as `LANE_GATE_MEM_FULL_AVG10` into every `lane-gate-REPO.env`; any other value SHALL fail the play before the env files are written, naming the variable.

#### Scenario: the bound renders and a bad one fails {#deployment/FR-9175/S1}
- **GIVEN** a converge with `lagrange_loop_lane_gate_mem_full_avg10` of 0, 101 or `high`, and one with the default
- **WHEN** the play runs
- **THEN** the first three fail naming the variable and write no `lane-gate-demo.env`, and the last writes `LANE_GATE_MEM_FULL_AVG10=5`
