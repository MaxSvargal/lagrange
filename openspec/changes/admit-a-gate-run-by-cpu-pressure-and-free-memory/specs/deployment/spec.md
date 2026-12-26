## ADDED Requirements

### Requirement: `deployment/FR-1586` - a lane-gate run is admitted by CPU pressure and free memory

Before a run of `lagrange-lane-gate REPO GATE` takes a seat, when `/proc/pressure/cpu` (or the file
`LAGRANGE_LANE_GATE_PRESSURE` names) is readable, the script SHALL refuse the claim while its `some avg60` is at or over
`LANE_GATE_CPU_PRESSURE` (default 20), and SHALL NOT apply the idle-core floor or the load ceiling. When
`/proc/meminfo` (or `LAGRANGE_LANE_GATE_MEMINFO`) is readable, it SHALL refuse the claim when `MemAvailable`, less the
sum over the admitted running runs of their expected peak less their unit's `memory.current`, is under the run's
expected peak plus `LANE_GATE_MEM_RESERVE_MB` (default 4096). The expected peak SHALL be the largest recorded peak of
the last five finished runs of the same repository and gate, else the 95th percentile of the last 40 finished runs of
the repository and the gate's kind (the task of a `mix:` gate, a `gatehouse.step` with its steps, or `files`) once ten
are recorded, else `LANE_GATE_PEAK_MB_LIGHT` (default 6144) for
`precommit` and `precommit-step:*`, else `LANE_GATE_PEAK_MB_HEAVY` (default 8192) for `prepush` and `step:*`. A
refusal SHALL exit 75, start no unit and name the figures it compared. With the pressure file unreadable, the floor and
the ceiling SHALL decide as before. The seat count, the seat kept for light runs and the cost rule of
`testing/FR-1571` SHALL still apply.

#### Scenario: a busy-looking load with idle CPU admits a precommit {#deployment/FR-1586/S1}
- **GIVEN** `nproc` 64, a load file reading `134.00 120.00 90.00 3/900 1234`, a pressure file whose `some avg60` is 12.40, `MemAvailable` of 30 GB and no recorded peaks
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it takes the seat and runs, where the base refused it as 0 idle cores below the floor

#### Scenario: pressure over the bound refuses {#deployment/FR-1586/S2}
- **GIVEN** the host of S1 with `some avg60` 23.80
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** the entry exits 75 with `cpu pressure 23.80 at or over the bound 20 (some avg60); the host is busy` and starts no unit

#### Scenario: a heavy run waits for its peak {#deployment/FR-1586/S3}
- **GIVEN** `some avg60` 5.00, `MemAvailable` of 24000 MB, one admitted running run with a recorded peak of 20600 MB whose unit holds 8000 MB, and five recorded `prepush` peaks of the repository whose largest is 4500 MB
- **WHEN** a `prepush` bundle arrives with a seat free
- **THEN** it is admitted, 11400 MB being left over 4500 MB plus 4096 MB; with `MemAvailable` 20000 MB the entry exits 75 with `MemAvailable 20000 MB less 12600 MB still due to admitted runs leaves 7400 MB, under the peak 4500 MB of REPO prepush plus the reserve 4096 MB; the host is busy` and starts no unit

#### Scenario: no pressure file falls back to the load rule {#deployment/FR-1586/S4}
- **GIVEN** no readable pressure file, `nproc` 32, the floor 4 and a one-minute load of 30
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it exits 75 with the base line `2 idle cores of 32, below the floor of 4 (load 30.00); the host is busy`

#### Scenario: a new gate counts the peaks of its kind {#deployment/FR-1586/S5}
- **GIVEN** `MemAvailable` of 4500 MB, no admitted run, twelve recorded `mix test` runs of the repository with peaks of 501 to 512 MB, and twelve `mix compile` runs of 7000 MB
- **WHEN** a `mix test` gate with a work tree never seen arrives with a seat free
- **THEN** it is counted at 512 MB, not at the fallback of 6144 MB; with nine recorded `mix test` runs it is counted at 6144 MB

### Requirement: `deployment/FR-1587` - the host role sets the pressure bound, the fallback peaks and the reserve

The `loop_host` role SHALL take `lagrange_loop_lane_gate_cpu_pressure` (a number over 0 and at most 100, default 20),
`lagrange_loop_lane_gate_peak_mb_light` (default 6144), `lagrange_loop_lane_gate_peak_mb_heavy` (default 8192) and
`lagrange_loop_lane_gate_mem_reserve_mb` (default 4096), whole numbers over 0, and SHALL render
`LANE_GATE_CPU_PRESSURE`, `LANE_GATE_PEAK_MB_LIGHT`, `LANE_GATE_PEAK_MB_HEAVY` and `LANE_GATE_MEM_RESERVE_MB` into
every lane-gate env file. A value out of range SHALL fail the play before any file is written, naming the variable.

#### Scenario: the defaults render {#deployment/FR-1587/S1}
- **GIVEN** a converge that sets none of the four
- **WHEN** the play renders the lane-gate env files
- **THEN** each holds `LANE_GATE_CPU_PRESSURE=20`, `LANE_GATE_PEAK_MB_LIGHT=6144`, `LANE_GATE_PEAK_MB_HEAVY=8192` and `LANE_GATE_MEM_RESERVE_MB=4096`

#### Scenario: a bad bound fails the play {#deployment/FR-1587/S2}
- **GIVEN** a converge with `lagrange_loop_lane_gate_cpu_pressure: 0` or `lagrange_loop_lane_gate_peak_mb_heavy: big`
- **WHEN** the play runs
- **THEN** it fails before the env files are written, naming the variable
