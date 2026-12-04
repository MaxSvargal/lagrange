## ADDED Requirements

### Requirement: `deployment/FR-1589` - a check host runs idle work in a low-weight filler slice

On a host whose `lagrange_loop_host_kind` is `check`, the `loop_host` role SHALL write `lagrange-filler.slice` with
`CPUWeight=10`, `IOWeight=10`, `MemoryHigh` and `MemoryMax` from `lagrange_loop_filler_memory_high` (default 25%) and
`lagrange_loop_filler_memory_max` (default 30%), and an enabled `lagrange-filler.timer` every 5 minutes whose service
runs `lagrange-filler`. A `loop` host SHALL get neither. `lagrange-filler` SHALL start at most one job, as a unit of
`lagrange-filler.slice` with `Nice=19`, and only when no filler unit runs, `/proc/pressure/cpu` `some avg60` is under
`LANE_GATE_CPU_PRESSURE`, `MemAvailable` is at least `LANE_GATE_PEAK_MB_HEAVY` plus `LANE_GATE_MEM_RESERVE_MB`, and no
lane-gate claim waited within `lagrange_loop_filler_calm_s` (default 300). The job SHALL be the first due of: the warm
build of `deployment/FR-1523` for a repository whose `main` moved since its last fill; the whole proof of `main` that the
check host's nightly and idle proofs run, for a tip without a whole verdict; `mix gatehouse.flake` with `--repeat 5`
over the test files changed on `main` in the last 24 hours that have no repeat run on that tree.

#### Scenario: a moved main gets its warm build first {#deployment/FR-1589/S1}
- **GIVEN** a fixture check host with pressure 3.00, 40 GB available, no waited claim, a `main` that moved since the warm fill and a tip without a whole verdict
- **WHEN** `lagrange-filler` runs
- **THEN** it starts one unit in `lagrange-filler.slice` with `Nice=19` for the warm build, and the next run while that unit lives starts nothing

#### Scenario: a busy or waited host starts nothing {#deployment/FR-1589/S2}
- **GIVEN** the host of S1 once with pressure 25.00, once with 6 GB available, once with a claim that waited 100 s ago
- **WHEN** `lagrange-filler` runs
- **THEN** it starts no unit in each case and says which bound held it

#### Scenario: repeat runs come after the proofs {#deployment/FR-1589/S3}
- **GIVEN** a warm build of the current `main`, a whole verdict for its tip, and two test files changed on `main` in the last 24 hours, one already repeated on that tree
- **WHEN** `lagrange-filler` runs
- **THEN** it starts `mix gatehouse.flake` with `--repeat 5` over the other file only

#### Scenario: the role writes the filler only on a check host {#deployment/FR-1589/S4}
- **GIVEN** a converge of a `check` host and one of a `loop` host
- **WHEN** the play renders the units
- **THEN** the check host has `lagrange-filler.slice` with `CPUWeight=10`, `IOWeight=10`, `MemoryHigh=25%` and `MemoryMax=30%` and the enabled timer; the loop host has neither

### Requirement: `deployment/FR-1590` - a waiting lane-gate claim pauses or stops the filler at once

When `lagrange-lane-gate` would refuse or queue a claim for a host reason (CPU pressure, memory, or the load fallback),
it SHALL first record the wait in the lane-gate log directory's `filler.waited`, freeze `lagrange-filler.slice` for a
pressure or load reason or stop the running filler unit for a memory reason, wait up to 10 s and judge the claim again;
only a claim still refused SHALL exit 75 or queue. `lagrange-filler` SHALL thaw the slice when `filler.waited` is older
than `lagrange_loop_filler_calm_s`. A claim refused for its repository's seats SHALL not touch the filler.

#### Scenario: pressure freezes the filler and the claim runs {#deployment/FR-1590/S1}
- **GIVEN** a running filler unit and a pressure file reading 23.00, then 12.00 after the freeze
- **WHEN** a `precommit` bundle arrives with a seat free
- **THEN** the entry froze `lagrange-filler.slice`, took the seat and ran, and `filler.waited` holds the claim's time

#### Scenario: memory stops the filler {#deployment/FR-1590/S2}
- **GIVEN** a running filler unit and `MemAvailable` under the run's peak plus the reserve until the unit stops
- **WHEN** a `prepush` bundle arrives with a seat free
- **THEN** the entry stopped the filler unit and ran

#### Scenario: seats do not touch the filler, calm thaws it {#deployment/FR-1590/S3}
- **GIVEN** every seat of the repository held, and later a frozen slice with `filler.waited` 400 s old
- **WHEN** a bundle arrives, and later `lagrange-filler` runs
- **THEN** the entry exits 75 naming the seats with the filler untouched, and `lagrange-filler` thaws the slice
