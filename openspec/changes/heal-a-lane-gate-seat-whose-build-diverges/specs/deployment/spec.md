## ADDED Requirements

### Requirement: `deployment/FR-1932` - the lane gate records each run per seat and finds a diverged seat

Each lane-gate run that ends SHALL append one row to REPO's seat log with its time, seat, gate, tree, exit and failed
steps. A red run's seat SHALL be suspect when a step it failed passed for the same tree on another seat in that log, or
when its run log matches the dependency error pattern of the seat settings. A red whose failed steps fail on every seat
that ran the tree SHALL NOT make a seat suspect.

#### Scenario: each run leaves one row naming its seat {#deployment/FR-1932/S1}
- **GIVEN** two seats of a repository and a red precommit on seat 2 whose verdict line names `gettext`
- **WHEN** the run ends
- **THEN** the seat log holds one row with seat 2, the gate, the tree, exit 1 and `gettext`

#### Scenario: the same tree green elsewhere makes the seat suspect {#deployment/FR-1932/S2}
- **GIVEN** a seat log row of tree T green on seat 1
- **WHEN** a run of tree T on seat 2 fails `gettext`
- **THEN** seat 2 is suspect for `gettext`

#### Scenario: a dependency option error makes the seat suspect {#deployment/FR-1932/S3}
- **GIVEN** no other row of the tree
- **WHEN** a run's log holds `required :repo option not found`
- **THEN** its seat is suspect

#### Scenario: a red on every seat is no divergence {#deployment/FR-1932/S4}
- **GIVEN** a seat log row of tree T red on seat 1 on `credo`
- **WHEN** a run of tree T on seat 2 fails `credo` with no dependency error
- **THEN** no seat is suspect and nothing is rerun

### Requirement: `deployment/FR-1933` - a suspect seat is quarantined, healed under its lock and the run reruns once elsewhere

When a run's seat is suspect, the entry SHALL keep that seat's lock until its heal ends, SHALL remove only the seat
clone's root `_build/test` and each `packages/*/_build/test`, SHALL rerun the same bundle and gate once on another free
seat and exit with that run's status, and SHALL name both seats in its output and run log. A rerun SHALL NOT itself be
rerun.

#### Scenario: a diverged seat is healed and the verdict comes from another seat {#deployment/FR-1933/S1}
- **GIVEN** a suspect run on seat 2 and seat 1 free
- **WHEN** the entry ends the run
- **THEN** it prints `lane-gate: seat 2 of REPO diverged on gettext; healed; rerun on seat 1` and exits with seat 1's status

#### Scenario: the heal removes the test builds only {#deployment/FR-1933/S2}
- **GIVEN** seat 2's clone with `deps`, `_build/dev`, `_build/test` and `packages/a/_build/test`
- **WHEN** seat 2 is healed
- **THEN** both `_build/test` trees are gone, `deps` and `_build/dev` and every other seat's files are kept

#### Scenario: a quarantined seat takes no run {#deployment/FR-1933/S3}
- **GIVEN** seat 2 held by its heal
- **WHEN** another bundle claims a seat
- **THEN** it does not take seat 2 until the heal ended

#### Scenario: one rerun only {#deployment/FR-1933/S4}
- **GIVEN** a suspect run on seat 2 whose rerun on seat 1 is red on the same step
- **WHEN** the rerun ends
- **THEN** the entry exits with seat 1's red status, runs nothing more, and seat 2 is healed all the same

### Requirement: `deployment/FR-1934` - the lane gate reports seat health

`lagrange-lane-gate REPO seat-health` SHALL print, from the seat log, each seat's divergence events in the last 7 days
and, for each event, the minutes from its first suspect row to its heal row, without taking a seat or running a gate.

#### Scenario: events and minutes per seat {#deployment/FR-1934/S1}
- **GIVEN** a seat log with seat 2 suspect at 03:47 and healed at 03:55, and no event on seat 1
- **WHEN** `seat-health` runs
- **THEN** it prints seat 2 with 1 event of 8 minutes, seat 1 with 0 events, and no seat lock was taken
