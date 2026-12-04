## ADDED Requirements

### Requirement: `deployment/FR-1498` - the loop host refreshes dependency locks weekly and lands them on green

The loop_host role SHALL install `lagrange-deps-refresh` and a weekly user
timer per repository marked prepush. Each run SHALL clone the mirror's main,
run each tracked lock's writer within the ranges its manifest allows, and
commit the locks it moved as one commit. With no lock moved it SHALL write
`unchanged` and run no prepush. Otherwise it SHALL prove the commit with the
prepush helper; on green it SHALL move the mirror's main to it when main has
not moved since the clone, else push it as `deps/refresh-YYYY-MM-DD`; on red
it SHALL push that branch and name the red. Each run SHALL write its outcome
to `MIRROR/lagrange-deps-refresh` and one verdict row when the writer is
installed.

#### Scenario: a green refresh moves main {#deployment/FR-1498/S1}
- **GIVEN** a mirror whose main pins a dependency below the newest version its range allows, and a prepush helper stub that passes
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** the mirror's main is one commit ahead holding the moved lock, and the outcome file names it as landed

#### Scenario: a red or overtaken refresh lands as a branch {#deployment/FR-1498/S2}
- **GIVEN** the same mirror and a prepush helper stub that fails, or one that passes while main moves meanwhile
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** main is left where it is, `deps/refresh-YYYY-MM-DD` holds the refresh commit, and the outcome file names the red or the moved main

#### Scenario: nothing to update {#deployment/FR-1498/S3}
- **GIVEN** a mirror whose locks are current
- **WHEN** `lagrange-deps-refresh` runs
- **THEN** no prepush is run and the outcome file says `unchanged`
