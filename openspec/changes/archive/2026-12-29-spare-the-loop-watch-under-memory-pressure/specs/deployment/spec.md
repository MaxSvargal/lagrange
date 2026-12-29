## ADDED Requirements

### Requirement: `deployment/FR-9176` - memory pressure on a loop host ends a seat run before a watch

The `loop_host` role SHALL give each watched row's loop unit `ManagedOOMPreference=avoid` and a `MemoryMin` of
`lagrange_loop_watch_memory_min_pct` (2) percent of physical memory, and SHALL hold the sum over the watched rows as
`MemoryMin` on the owner's `app.slice`, `user@UID.service`, `user-UID.slice` and `user.slice`. It SHALL fail the play,
naming the floor and the ceiling, when that sum is not under `app.slice`'s `MemoryHigh`, before it writes a slice.
`lagrange-runs.slice` SHALL carry `ManagedOOMPreference=prefer`, which each lane-gate seat run takes from its slice
(a user manager refuses that property on a transient unit), and a seat run SHALL carry `OOMScoreAdjust=500`. A row without watch SHALL keep no such drop-in. This is the loop host's part of
`deployment/FR-017`.

#### Scenario: the watches' floor holds up to user.slice {#deployment/FR-9176/S1}
- **GIVEN** two watched rows and one row without watch
- **WHEN** the role writes the account's slices
- **THEN** `app.slice` and the drop-ins of `user.slice`, `user-UID.slice` and `user@UID.service` set `MemoryMin=4%`,
  `lagrange-runs.slice` sets `ManagedOOMPreference=prefer`, the system manager reloads, and a second converge reports
  no change

#### Scenario: a floor that does not fit is refused {#deployment/FR-9176/S2}
- **GIVEN** two watched rows at 30% each and `app.slice`'s `MemoryHigh` of 50%
- **WHEN** the role writes the account's slices
- **THEN** the play fails naming 60% and 50%, and no slice file is written

#### Scenario: a watched loop unit is the one oomd avoids {#deployment/FR-9176/S3}
- **GIVEN** a watched row and a row without watch, each with its loop unit
- **WHEN** the role converges the owner's checkouts
- **THEN** the watched unit's drop-in sets `ManagedOOMPreference=avoid` and `MemoryMin=2%`, and the other unit has none

### Requirement: `deployment/FR-2638` - a lane-gate run waits while memory is pressed

While `/proc/pressure/memory` is readable, `lagrange-lane-gate` SHALL refuse a claim with "memory pressure P over the
bound B (full avg10); the host is busy" while its `full avg10` is over `LANE_GATE_MEM_PRESSURE`, default 10, rendered
from `lagrange_loop_lane_gate_mem_pressure` (a number over 0 and at most 100). The refusal SHALL be a host refusal as
in `deployment/FR-1586`: exit 75 starting nothing, which a client with `--wait`, a landing and the prove of main wait
out. A heavy claim with `--wait` SHALL wait in the heavy queue while memory is pressed, at most
`LANE_GATE_LOAD_WAIT_S`, and say it waits on the memory pressure.
The figure SHALL count as 0.00 while one unit of `lagrange-runs.slice` in use at 95% or more of its own `memory.high` or
`memory.max` has a `full avg10` at least as high: the kernel slows that unit alone, and memory is not short for others.
The refusals on free memory (`deployment/FR-9337`) and on the slice's room (`deployment/FR-9392`) SHALL stand.

#### Scenario: a claim waits out memory pressure {#deployment/FR-2638/S1}
- **GIVEN** a converged lane gate and `full avg10` of 39.12
- **WHEN** a precommit arrives, and again at `full avg10` of 10.00
- **THEN** the first exits 75 naming 39.12 and the bound 10 and starts nothing, the second runs in a seat of `lagrange-runs.slice` whose unit
  carries `OOMScoreAdjust=500` and no `ManagedOOMPreference` of its own

#### Scenario: a heavy run with --wait waits in the heavy queue {#deployment/FR-2638/S2}
- **GIVEN** `full avg10` of 25.00
- **WHEN** a prepush arrives with `--wait`
- **THEN** it says it waits in the heavy queue on the memory pressure and runs once `full avg10` falls under the bound,
  and with `LANE_GATE_LOAD_WAIT_S=2` it exits 75 after 2 s, starting nothing

#### Scenario: a run at its own cap holds back no other claim {#deployment/FR-2638/S3}
- **GIVEN** a host `full avg10` of 15.68, free memory over the floor, and a unit of the slice at its `memory.high` with a
  `full avg10` of 53.53
- **WHEN** a precommit arrives, and again with that unit under its cap, or with its `full avg10` at 12.00
- **THEN** the first runs, and the other two exit 75 naming 15.68 and the bound 10
