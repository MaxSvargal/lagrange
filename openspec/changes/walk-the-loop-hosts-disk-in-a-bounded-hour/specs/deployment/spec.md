## ADDED Requirements

### Requirement: `deployment/FR-9393` - the loop host's long walks never overlap, are bounded per hour and resume where they stopped

`lagrange-health-units --disk` and `lagrange-disk-keeper` SHALL each hold the file lock `LAGRANGE_WALK_LOCK` (default `/run/lagrange-walk.lock`) while they run. A disk pass that finds it held SHALL write `skipped: another walk holds LOCK`, exit 0 and not stamp `.stamp-disk`. A keeper pass SHALL wait for it up to `LAGRANGE_WALK_LOCK_WAIT` (900) seconds and exit 75 past that.

The disk pass SHALL measure the seat whose last line is oldest first, SHALL stop measuring when `LAGRANGE_WALK_SECONDS` (300) has passed or `LAGRANGE_WALK_HOUR_SECONDS` (540) less what the hour's earlier passes spent (`DIR/.walk-budget-disk`) is used, and SHALL print and keep the last line of each seat it did not measure. Its first measured tree SHALL be allowed to run to 600 s or the budget left. The keeper's reclaim (`deployment/FR-9183`) SHALL walk one top entry of a home at a time, starting at the entry the last pass stopped in (`LAGRANGE_DISK_KEEPER_STATE`), SHALL stop between entries and records after `LAGRANGE_DISK_KEEPER_WALL` (540) seconds, and SHALL reclaim the lagrange-mix deps caches of a home only in a pass that has walked all its entries since the round began; `lagrange-mix` SHALL mark the deps cache of each run as used now, so a cache taken up during a round is not quiet. Each pass SHALL do at least one seat, entry or record.

#### Scenario: another walk holds the lock {#deployment/FR-9393/S1}
- **GIVEN** a process holds the walk lock and a lane-gate seat is unmeasured
- **WHEN** the disk pass runs
- **THEN** it prints `skipped: another walk holds`, runs no `du` and writes no seatdisk file

#### Scenario: a disk pass past its deadline resumes with the seat it left {#deployment/FR-9393/S2}
- **GIVEN** two seats and `LAGRANGE_WALK_SECONDS=0`
- **WHEN** the pass runs twice
- **THEN** the first measures one seat and the second measures the other, and the file then holds both lines

#### Scenario: a seat the pass did not reach keeps its last line {#deployment/FR-9393/S3}
- **GIVEN** two measured seats past their hour and `LAGRANGE_WALK_HOUR_SECONDS=0`
- **WHEN** the pass runs
- **THEN** no `du` runs and the file still holds both seats' last lines

#### Scenario: the keeper waits for the lock {#deployment/FR-9393/S4}
- **GIVEN** a process holds the walk lock and `LAGRANGE_WALK_LOCK_WAIT=1`
- **WHEN** the keeper runs
- **THEN** it exits 75, names the skipped pass and removes nothing

#### Scenario: the keeper's reclaim resumes where it stopped {#deployment/FR-9393/S5}
- **GIVEN** a home under the floor with dead and quiet entries in several top entries and `LAGRANGE_DISK_KEEPER_WALL=0`
- **WHEN** the keeper runs once, then repeatedly
- **THEN** the first pass leaves later entries alone and writes a cursor, and the passes together remove every dead and quiet path and keep every live one
