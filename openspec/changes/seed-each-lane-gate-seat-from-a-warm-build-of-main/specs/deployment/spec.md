## ADDED Requirements

### Requirement: `deployment/FR-1523` - a lane-gate seat starts from a warm build of main

The check host SHALL keep, per lane-gate repository, one build of the remote's `main` (`deps` and `_build/test`, repository apps included) refreshed when `main` moved and the previous fill is at least 30 minutes old. Before a run, a seat whose build was seeded from an older warm commit, or from none, SHALL replace its `deps` and `_build/test` with that warm build. A seat whose build is newer SHALL keep its own.

#### Scenario: a stale seat starts from main {#deployment/FR-1523/S1}
- **GIVEN** a warm build of `main` at commit M and a seat whose build was last made for an unrelated lane tree
- **WHEN** a run of a tree one commit on top of M takes that seat
- **THEN** the seat log says `seeded from main M` and the compile builds only the files that commit changed

#### Scenario: a failed fill leaves seats as they are {#deployment/FR-1523/S2}
- **GIVEN** a warm fill that failed and no `COMPLETE` marker
- **WHEN** a run takes a seat
- **THEN** the seat compiles from its own build, as today, and the run is not refused

### Requirement: `deployment/FR-1524` - a seat fetches dependencies only when the lock moved

A seat SHALL run `mix deps.get` before a run only when the run's `mix.lock` differs from the lock its `deps` were fetched for, or when Mix reports unchecked dependencies.

#### Scenario: an unchanged lock fetches nothing {#deployment/FR-1524/S1}
- **GIVEN** a seat whose `deps` were fetched for the run's `mix.lock`
- **WHEN** the run starts
- **THEN** no `mix deps.get` ran before the gate

#### Scenario: a moved lock fetches {#deployment/FR-1524/S2}
- **GIVEN** the seat of S1 and a run whose `mix.lock` adds one dependency
- **WHEN** the run starts
- **THEN** `mix deps.get` ran once before the gate
