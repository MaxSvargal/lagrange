## ADDED Requirements

### Requirement: `coding-loop/FR-1648` - the health pass alerts on a green behind main and on two red nightly proofs

The health pass (`coding-loop/FR-1616`) SHALL, for each loop repository whose mirror holds `refs/heads/green`, find `green:behind:REPO` when `main` is ahead of green and green's committer time is older than 24 hours, naming the green sha, its age and the number of `main` commits behind it. It SHALL find `green:proofs:REPO` when the two newest `green-full` verdict rows of the repository in the host's verdict stream are both `red`, naming both commits, their failed steps and their log paths. A green equal to `main` SHALL never be found on age. An unreadable stream SHALL be `health:unread:verdicts`. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a green eight days behind main {#coding-loop/FR-1648/S1}
- **GIVEN** a bare fixture mirror whose green is committed 8 days before the pass and 40 commits behind main
- **WHEN** the health pass runs
- **THEN** it finds `green:behind:REPO` naming the green sha, `8 days` and `40` commits, and one alert item is open for it

#### Scenario: an old green equal to main {#coding-loop/FR-1648/S2}
- **GIVEN** a fixture mirror whose green equals main and is committed 8 days before the pass
- **WHEN** the health pass runs
- **THEN** it finds no `green:` finding

#### Scenario: two red nightly proofs in a row {#coding-loop/FR-1648/S3}
- **GIVEN** a fixture stream whose two newest `green-full` verdict rows of the repository are red, one with exit 124
- **WHEN** the health pass runs
- **THEN** it finds `green:proofs:REPO` naming both commits, their failed steps and their logs; a stream whose newest row is green, or that holds one red row only, gives none

#### Scenario: a passing proof resolves both alerts {#coding-loop/FR-1648/S4}
- **GIVEN** open `green:behind:REPO` and `green:proofs:REPO` alerts, then a `green` row and green moved to main
- **WHEN** the health pass runs again
- **THEN** both alerts are resolved
