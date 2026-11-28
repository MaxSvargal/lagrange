## ADDED Requirements

### Requirement: `deployment/FR-1619` - a lane gate seat checks its checkout's lock before it takes the run

After it checks the run's commit out, the lane gate SHALL compare the checkout's `mix.lock` with the lock its `deps` were last fetched for, fetch once on a mismatch, and on a failed fetch SHALL end the run with exit 75 and the line `lane-gate: seat N of REPO is not ready: LINE` before any gate step runs.

#### Scenario: a failed fetch on a moved lock is environment {#deployment/FR-1619/S1}
- **GIVEN** a seat whose deps were fetched for lock A, a bundle whose `mix.lock` is B, and a stub `mix deps.get` that fails
- **WHEN** the lane gate runs `precommit`
- **THEN** it exits 75 with `is not ready:` and the stub gate command never ran

#### Scenario: an unchanged lock fetches nothing {#deployment/FR-1619/S2}
- **GIVEN** a seat whose deps were fetched for lock A and a bundle whose `mix.lock` is A
- **WHEN** the lane gate runs `precommit`
- **THEN** the stub `mix deps.get` was not called before the gate

### Requirement: `deployment/FR-1620` - the lane gate prints its run directory count

The lane gate's first line `lane-gate: seat N of REPO runs tree TREE ...` SHALL end with `; /tmp/gl-*: N, oldest H h`, N the number of `gl-*` directories at the top of the host's temp directory and H the age in hours of the oldest.

#### Scenario: the first line names the count {#deployment/FR-1620/S1}
- **GIVEN** a temp directory with three `gl-*` directories, the oldest 30 hours old
- **WHEN** the lane gate starts a run
- **THEN** its first line ends with `; /tmp/gl-*: 3, oldest 30 h`
