## ADDED Requirements

### Requirement: `deployment/FR-430` - the loop host records the coverage map after each passed whole proof

After a whole proof by `lagrange-green` (`deployment/FR-295`) passes,
`lagrange-green` SHALL start the coverage run of `testing/FR-1381` on the
proven commit in a seat's clone and, when it ends with a map, move
`refs/gatehouse/coverage` in the mirror to that map; a failed or refused
coverage run SHALL leave the ref, write the reason to
`lagrange-coverage-failed` in the mirror and not change the proof's exit
status or `green`. `lagrange-lane-gate` SHALL fetch `refs/gatehouse/coverage`
from the mirror into the seat's clone with the branches it fetches.

#### Scenario: a passed whole proof moves the map {#deployment/FR-430/S1}
- **GIVEN** a converged loop host and a nightly whole proof of the tip that passes
- **WHEN** `lagrange-green` runs
- **THEN** it runs the coverage run on the tip and the mirror's `refs/gatehouse/coverage` names the tip

#### Scenario: a failed coverage run keeps the proof green {#deployment/FR-430/S2}
- **GIVEN** a passed whole proof and a coverage run that fails
- **WHEN** `lagrange-green` runs
- **THEN** `green` moves to the tip, the map ref is unchanged, `lagrange-coverage-failed` names the tip and the reason, and the script exits 0

#### Scenario: a lane gate seat sees the map {#deployment/FR-430/S3}
- **GIVEN** a mirror whose `refs/gatehouse/coverage` names a map
- **WHEN** `lagrange-lane-gate REPO precommit` runs a bundle
- **THEN** the seat's clone holds `refs/gatehouse/coverage` at the mirror's commit
