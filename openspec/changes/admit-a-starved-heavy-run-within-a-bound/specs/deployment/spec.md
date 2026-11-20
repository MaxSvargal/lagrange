## ADDED Requirements

### Requirement: `deployment/FR-449` - a lane-gate claim yields to an aged heavy run and reads the five-minute load

`lagrange-lane-gate REPO [GATE] < BUNDLE` (`deployment/FR-370`,
`deployment/FR-422`) SHALL compare the five-minute load average (the second
field of `/proc/loadavg`, or of `LAGRANGE_LANE_GATE_LOADAVG`) with its
ceiling for a `prepush` or `step:NAME` claim. While a heavy run of the
account's queues is aged (`testing/FR-1408`) and refreshed within 60 s, a
`precommit` claim SHALL be refused with the busy exit 75 and the line
`lagrange-lane-gate: heavy run ID has waited S s on the load; new precommits
wait`, unless no lane-gate seat of REPO is held. The idle-core floor of a
`precommit` claim SHALL keep the one-minute figure.

#### Scenario: a precommit yields to an aged run {#deployment/FR-449/S1}
- **GIVEN** an aged heavy run `r7` published 5 s ago with 1000 s kept back, seat 1 of `lagrange` held and seat 2 free
- **WHEN** a `precommit` bundle arrives
- **THEN** the entry exits 75 with the line naming `r7` and 1000 s, takes no seat and starts no unit

#### Scenario: with no seat held the precommit runs {#deployment/FR-449/S2}
- **GIVEN** the aged run of S1 and no lane-gate seat of `lagrange` held
- **WHEN** a `precommit` bundle arrives
- **THEN** it takes seat 1 and runs

#### Scenario: a heavy claim reads the five-minute load {#deployment/FR-449/S3}
- **GIVEN** 16 cores, a ceiling of 24 and a load file reading `26.10 22.40 21.00 3/900 1234`
- **WHEN** a `prepush` bundle arrives with a seat free
- **THEN** it takes the seat and runs
