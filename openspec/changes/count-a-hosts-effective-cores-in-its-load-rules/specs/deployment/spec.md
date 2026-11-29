## ADDED Requirements

### Requirement: `deployment/FR-538` - the lane gate's load rules count the host's effective cores

`lagrange-lane-gate REPO [GATE] < BUNDLE` SHALL compute its cores before it
applies the prepush ceiling of `deployment/FR-449` and the precommit's
idle-core floor.

The cores SHALL be:
- `LANE_GATE_LOAD_CORES`, when it is a whole number over 0.
- Otherwise, `nproc` times one minus the stolen share, rounded down and at
  least 1.

The stolen share SHALL be read from two readings of the `cpu` line of
`/proc/stat` (or of the files `LAGRANGE_LANE_GATE_STAT` names), taken about
one second apart. It SHALL be the steal ticks over the user, nice, system,
irq, softirq and steal ticks between the readings. It SHALL be 0 in three
cases:
- the line has no steal column;
- those ticks are under 5% of all ticks between the readings;
- a reading fails.

The ceiling SHALL be `LANE_GATE_LOAD_PER_CPU` (1.5) times the cores. A
precommit's idle cores SHALL be the cores minus the one-minute load. A
refusal on the load SHALL name the cores, `nproc` and the stolen share, as
in `load L at or over the ceiling C of N effective cores (V vCPUs, S%
stolen); the host is busy`.

#### Scenario: a stolen host refuses a prepush under the vCPU ceiling {#deployment/FR-538/S1}
- **GIVEN** `nproc` 32, no `LANE_GATE_LOAD_CORES`, two readings whose ticks between them are 2870 user, 1578 nice, 1386 system, 4547 idle, 34 iowait, 124 softirq and 7143 steal, and a load file reading `30.00 25.00 20.00 3/900 1234`
- **WHEN** a `prepush` bundle arrives with a seat free
- **THEN** the entry exits 75 with `load 25.00 at or over the ceiling 21 of 14 effective cores (32 vCPUs, 54% stolen); the host is busy`, takes no seat and starts no unit

#### Scenario: a precommit counts its idle cores from the effective cores {#deployment/FR-538/S2}
- **GIVEN** the readings of S1, the floor 4 and a load file whose one-minute figure is 9.00
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** it takes the seat and runs; with a one-minute figure of 11.00 it exits 75 with a line naming 3 idle cores of 14 effective cores, 32 vCPUs and 54% stolen

#### Scenario: a set core count or an idle sample needs no steal {#deployment/FR-538/S3}
- **GIVEN** `nproc` 32 and a load file reading `30.00 25.00 20.00 3/900 1234`
- **WHEN** a `prepush` bundle arrives once with `LANE_GATE_LOAD_CORES=17` and the readings of S1, and once with no `LANE_GATE_LOAD_CORES` and readings whose busy and steal ticks are 2% of all ticks
- **THEN** the first is admitted under the ceiling 25.5 of 17 effective cores, and the second under the ceiling 48 of 32 effective cores with 0% stolen

### Requirement: `deployment/FR-539` - the host role sets the load per CPU and the effective cores

The `loop_host` role SHALL take two variables:
- `lagrange_loop_load_per_cpu`, a positive number, default 1.5.
- `lagrange_loop_effective_cores`, a whole number of at least 0, default 0
  (measure).

It SHALL render `LANE_GATE_LOAD_PER_CPU` and `LANE_GATE_LOAD_CORES` from
them into every lane-gate env file. It SHALL render `GATEHOUSE_LOAD_PER_CPU`
into every prepush env file. When `lagrange_loop_effective_cores` is over 0,
it SHALL also render `GATEHOUSE_SEAT_CPUS` there. A value of either
variable outside its range SHALL fail the play before any file is written,
with a message that names the variable.

#### Scenario: a host with steal sets both {#deployment/FR-539/S1}
- **GIVEN** a converge with `lagrange_loop_load_per_cpu: 1.5` and `lagrange_loop_effective_cores: 17`
- **WHEN** the play renders the env files
- **THEN** each lane-gate env file holds `LANE_GATE_LOAD_PER_CPU=1.5` and `LANE_GATE_LOAD_CORES=17`, and each prepush env file holds `GATEHOUSE_LOAD_PER_CPU=1.5` and `GATEHOUSE_SEAT_CPUS=17`

#### Scenario: the defaults measure {#deployment/FR-539/S2}
- **GIVEN** a converge that sets neither variable
- **WHEN** the play renders the env files
- **THEN** each lane-gate env file holds `LANE_GATE_LOAD_PER_CPU=1.5` and `LANE_GATE_LOAD_CORES=0`, and no prepush env file holds `GATEHOUSE_SEAT_CPUS`

#### Scenario: a bad value fails the play {#deployment/FR-539/S3}
- **GIVEN** a converge with `lagrange_loop_load_per_cpu: 0` or `lagrange_loop_effective_cores: many`
- **WHEN** the play runs
- **THEN** it fails before the env files are written, with a message that names the variable
