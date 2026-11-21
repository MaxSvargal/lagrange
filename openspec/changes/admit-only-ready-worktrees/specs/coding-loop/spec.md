## ADDED Requirements

### Requirement: `coding-loop/FR-686` - a worktree is ready before it takes a gate seat

Before a gate run takes a seat, its worktree SHALL pass a readiness check: dependencies match the lock file, the warm build is for this lock, and the disk is above the floor. When the only gap is unfetched dependencies, they SHALL be fetched and the check repeated once. Otherwise the run SHALL be refused with the cause named, without a queue ticket.

#### Scenario: unfetched dependencies are fetched before queueing {#coding-loop/FR-686/S1}
- **GIVEN** a worktree whose dependencies do not match `mix.lock`
- **WHEN** a gate run is submitted
- **THEN** the dependencies are fetched before the run takes a ticket, and the run is queued

#### Scenario: a full disk is refused at once {#coding-loop/FR-686/S2}
- **GIVEN** a host below its disk floor
- **WHEN** a gate run is submitted
- **THEN** the run is refused with the disk floor named and holds no ticket

### Requirement: `coding-loop/FR-687` - a gate run leaves no run directory behind

A gate run SHALL remove its `/tmp/gl-*` run directory when it ends, and a sweep SHALL remove such directories older than 24 hours.

#### Scenario: an orphaned run directory is swept {#coding-loop/FR-687/S1}
- **GIVEN** a `/tmp/gl-*` directory whose run ended 25 hours ago
- **WHEN** the sweep runs
- **THEN** the directory is removed
