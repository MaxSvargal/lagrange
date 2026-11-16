## ADDED Requirements

### Requirement: `deployment/FR-402` - a run on a passed base is cancelled as stale

When a run of `main` ends green and main moves to its commit, every running
prepush run of another branch whose commit does not contain the new main
SHALL be ended with exit 130, a verdict row `stale base` and the new main
short sha in its log. A queued run of another branch SHALL be ended so, and
SHALL leave the queue before it is admitted, only when its commit does not
contain the new main and its merge with the new main conflicts. A queued
run whose merge is clean SHALL stay queued, because its unit merges the new
main when it starts (`deployment/FR-416`). A run whose commit contains the
new main and any run of `main` SHALL be left alone.

#### Scenario: a running run falls behind {#deployment/FR-402/S1}
- **GIVEN** a running run of branch `lane` whose commit lacks main M
- **WHEN** a run of `main` ends green and main moves to M
- **THEN** the run is cancelled with exit 130, a `stale base` row naming M's short sha, and its seat is free

#### Scenario: a queued run falls behind {#deployment/FR-402/S2}
- **GIVEN** a queued run of `lane` whose commit lacks M and conflicts with it in `mix.lock`, a queued run of `lane2` whose commit lacks M and merges with it cleanly, and a queued run of `lane3` whose commit contains M
- **WHEN** main moves to M
- **THEN** the first ends `stale base` with exit 130 and never takes a seat, and the second and the third stay queued

#### Scenario: main itself {#deployment/FR-402/S3}
- **GIVEN** a queued run of `main`
- **WHEN** main moves
- **THEN** it is not cancelled as stale

### Requirement: `deployment/FR-403` - cancel ends a queued run that has no unit

`lagrange-prepush --cancel SHORTSHA` for a sha that is queued and has no
unit SHALL end the queue entry with exit 130 and print `cancelled queued
<id>`. A sha that is neither running nor queued SHALL still be refused.

#### Scenario: cancel a queued sha {#deployment/FR-403/S1}
- **GIVEN** a queued run of sha S with no unit
- **WHEN** `lagrange-prepush --cancel S` runs
- **THEN** it exits 0, the entry ends with exit 130, and `--wait` on its id returns 130

#### Scenario: an unknown sha {#deployment/FR-403/S2}
- **GIVEN** a sha that is neither running nor queued
- **WHEN** `lagrange-prepush --cancel` runs for it
- **THEN** it refuses and changes nothing
