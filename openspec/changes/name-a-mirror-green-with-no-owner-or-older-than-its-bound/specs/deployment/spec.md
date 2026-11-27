## ADDED Requirements

### Requirement: `deployment/FR-1584` - the check names a mirror green that has no owner or is too old

For each mirror whose forward holds `main` by `green` (`deployment/FR-443`) the estate SHALL declare the check host that proves it, and the estate check SHALL fail when that host has no `lagrange-green` unit for the mirror, naming mirror and host. The check SHALL also fail when `main` is ahead of the mirror's `refs/heads/green` and green's committer time is older than `green_max_age_hours` (36 when unset), naming the sha, its age and the number of `main` commits behind it. A green equal to `main` SHALL never fail on age.

#### Scenario: a mirror with no unit on its proving host {#deployment/FR-1584/S1}
- **GIVEN** a mirror that forwards with the hold, a declared check host and a unit list without `lagrange-green` for it
- **WHEN** the estate check runs
- **THEN** it fails naming the mirror and the host

#### Scenario: an old green behind main {#deployment/FR-1584/S2}
- **GIVEN** a mirror whose green is 7 days old and 40 commits behind main, and a unit present
- **WHEN** the estate check runs
- **THEN** it fails naming the green sha, `7 days` and `40` commits

#### Scenario: an old green equal to main {#deployment/FR-1584/S3}
- **GIVEN** a mirror whose green equals main and is 7 days old
- **WHEN** the estate check runs
- **THEN** it passes

#### Scenario: a mirror without the hold {#deployment/FR-1584/S4}
- **GIVEN** a mirror with no `green` ref and a forward that sends main at once
- **WHEN** the estate check runs
- **THEN** it reads no owner and no age
