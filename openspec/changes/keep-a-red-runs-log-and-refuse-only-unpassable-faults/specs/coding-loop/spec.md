## ADDED Requirements

### Requirement: `coding-loop/FR-820` - a red gate run keeps its run directory

A gate run SHALL remove its `/tmp/gl-*` run directory when it ends green and SHALL keep it when it ends red or raises, so the `full log at` path a red lane prints stays readable. The 24 hour sweep of `coding-loop/FR-692` SHALL remove a kept directory.

#### Scenario: a red run's log is readable after the run {#coding-loop/FR-820/S1}
- **GIVEN** a gate run in which one lane fails
- **WHEN** the run ends
- **THEN** the log path the lane line printed exists and holds the lane's output

#### Scenario: a green run's directory is removed {#coding-loop/FR-820/S2}
- **GIVEN** a gate run in which every lane passes
- **WHEN** the run ends
- **THEN** its `gl-*` directory does not exist

### Requirement: `coding-loop/FR-821` - only a fault a run cannot pass refuses it

The readiness check SHALL refuse a gate run only for a dangling build link, dependencies that do not match `mix.lock` after one fetch, or a disk under the floor. A dependency with native code and no built shared object (`no_shared_object`) SHALL only warn: the run goes on, one line per warning and one count line per finding kind are written at the head of the run's log.

#### Scenario: a dangling build link refuses the run {#coding-loop/FR-821/S1}
- **GIVEN** a worktree whose `_build` link points at a missing file
- **WHEN** a gate run is submitted
- **THEN** it is refused with the link named and takes no seat

#### Scenario: an unbuilt shared object only warns {#coding-loop/FR-821/S2}
- **GIVEN** a worktree with one `no_shared_object` finding and nothing else wrong
- **WHEN** a gate run is submitted
- **THEN** the run takes its seat and its log begins with `ready: warning no_shared_object` naming the dependency

#### Scenario: warnings are counted by kind {#coding-loop/FR-821/S3}
- **GIVEN** a worktree with two `no_shared_object` findings
- **WHEN** a gate run is submitted
- **THEN** its log holds the line `ready: warnings no_shared_object=2`

### Requirement: `coding-loop/FR-822` - skipping the readiness check is a flag and is recorded

`lagrange-lane-gate`, `mix gatehouse.remote` and `mix gatehouse.run` SHALL accept `--skip-ready-check`, and `Gate.check/4` given `ready: false` SHALL act as that flag. Whenever it is used the run record SHALL hold the line `ready check skipped (--skip-ready-check)`; without it the check runs as `coding-loop/FR-691` says.

#### Scenario: a skipped check is written in the run record {#coding-loop/FR-822/S1}
- **GIVEN** a worktree with unfetched dependencies and a gate run given `ready: false`
- **WHEN** the run ends
- **THEN** no fetch ran and its log holds `ready check skipped (--skip-ready-check)`

#### Scenario: the mix tasks take the flag {#coding-loop/FR-822/S2}
- **GIVEN** `mix gatehouse.run precommit` and `mix gatehouse.remote precommit`
- **WHEN** each is given `--skip-ready-check`
- **THEN** neither refuses the switch and each prints the skip line

#### Scenario: the lane-gate entry takes the flag {#coding-loop/FR-822/S3}
- **GIVEN** `lagrange-lane-gate REPO precommit --skip-ready-check` with a bundle
- **WHEN** the entry starts the run
- **THEN** it does not print its usage, and the run log holds the skip line
