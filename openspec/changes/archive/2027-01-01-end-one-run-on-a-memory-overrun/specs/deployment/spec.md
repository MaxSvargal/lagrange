## ADDED Requirements

### Requirement: `deployment/FR-9391` - a memory overrun ends one run and not the account's other work

The `loop_host` role SHALL set `ManagedOOMMemoryPressure=auto` on the owner's `user@UID.service`, with or without a
watched row, and `ManagedOOMMemoryPressure=kill` with a limit of 60 % on `lagrange-runs.slice`, and SHALL reload the
system manager when the first changes. Each unit the watch starts in that slice SHALL carry `OOMScoreAdjust=500`. A
lane-gate seat run of class `land` or `main` SHALL carry `OOMScoreAdjust=400` and `ManagedOOMPreference=avoid`.

#### Scenario: systemd-oomd judges the run slice only {#deployment/FR-9391/S1}
- **GIVEN** a loop account, with watched rows and without
- **WHEN** the role writes the account's slices
- **THEN** `user@UID.service` is set to `auto`, `lagrange-runs.slice` to `kill` at 60 %, and the system manager reloads

#### Scenario: a landing outlasts a lane {#deployment/FR-9391/S2}
- **GIVEN** a converged lane gate
- **WHEN** a claim of class `land` runs
- **THEN** its unit carries `OOMScoreAdjust=400` and `ManagedOOMPreference=avoid`

#### Scenario: the kernel picks a watch's run by size {#deployment/FR-9391/S3}
- **GIVEN** a watch with a ready change
- **WHEN** it starts the run's unit
- **THEN** the unit is in `lagrange-runs.slice` with `OOMScoreAdjust=500`

### Requirement: `deployment/FR-9392` - the lane gate starts a run only with room in its slice

`lagrange-lane-gate` SHALL refuse a claim with exit 75, naming `lagrange-runs.slice`, its room and its limit, while the
least room under a numeric `memory.high` or `memory.max` of that slice and the groups above it, counting
`inactive_file` as free, less a reserve of a tenth of that limit up to `LANE_GATE_MEM_RESERVE_MB` and the growth still
due to admitted runs, is under the run's expected peak or half that limit, whichever is less. The growth still due
SHALL count the loops, answers and lanes in the slice by the rule of `testing/FR-12282`, and the seats' runs by their
recorded peaks. A heavy claim with `--wait` SHALL wait in the heavy queue instead. A slice that cannot be read SHALL admit.

#### Scenario: a full slice refuses {#deployment/FR-9392/S1}
- **GIVEN** 40000 MB of `memory.high` and an expected peak of 6144 MB
- **WHEN** a precommit arrives at 10143 MB of room, and again at 10144 MB
- **THEN** the first exits 75 naming the slice and starts nothing, and the second runs

#### Scenario: a heavy run waits for room {#deployment/FR-9392/S2}
- **GIVEN** a full slice
- **WHEN** a prepush arrives with `--wait`
- **THEN** it waits in the heavy queue and runs once the slice has room

#### Scenario: what the slice's units still owe is no room {#deployment/FR-9392/S3}
- **GIVEN** a slice with room for the peak, and a loop that just started and holds 100 MB
- **WHEN** a precommit arrives
- **THEN** it exits 75 naming 1436 MB still due to admitted runs
