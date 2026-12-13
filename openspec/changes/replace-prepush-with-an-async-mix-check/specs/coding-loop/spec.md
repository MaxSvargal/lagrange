## ADDED Requirements

### Requirement: `coding-loop/FR-10023` - the repair of a red main names the culprit the check found

When the mirror's `lagrange-green-culprit` (`deployment/FR-9181`) names the red sha of the repair item (`coding-loop/FR-2230`), `Lagrange.Loop.MainRepair` SHALL store its culprit commit and changes in the item's data as `"culprit"` and `"culprit_changes"`, SHALL name both in the item's reason, and SHALL name both in the generated repair change's proposal and task, so the fix-forward goes to the culprit's change. A file naming another sha or no file SHALL leave the item as before; a `-` change list SHALL name the culprit commit alone. A culprit written after the item opened SHALL reach it on the next tick. The repair SHALL never revert the culprit.

#### Scenario: the culprit reaches the repair item and its change {#coding-loop/FR-10023/S1}
- **GIVEN** a mirror whose `lagrange-green-full` records sha R failed and whose `lagrange-green-culprit` holds R, culprit commit C and change `alpha`
- **WHEN** the repair tick runs
- **THEN** the `main-repair:R` item's data holds `"culprit" => C` and `"culprit_changes" => ["alpha"]`, its reason names C and `alpha`, and the files of the repair change name both in the proposal and the task; with a culprit file of another sha the item holds neither

## MODIFIED Requirements

### Requirement: `coding-loop/FR-1648` - the health pass alerts on a green behind main and on two red nightly proofs

The health pass (`coding-loop/FR-1616`) SHALL, for each loop repository whose mirror holds `refs/heads/green`, find `green:behind:REPO` when `main` is ahead of green and green's committer time is older than 24 hours, naming the green sha, its age and the number of `main` commits behind it. It SHALL find `green:proofs:REPO` when the two newest `green-full` verdict rows of the repository in the host's verdict stream are both `red`, naming both commits, their failed steps and their log paths. A green equal to `main` SHALL never be found on age. An unreadable stream SHALL be `health:unread:verdicts`. Each finding SHALL be an alert item of `coding-loop/FR-1617`. `lagrange-health.service` SHALL pass `--mirrors` over the mirror of every row of `lagrange_loop_repos`, so the pass reads them.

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

#### Scenario: the health unit reads every mirror {#coding-loop/FR-1648/S5}
- **GIVEN** a loop host whose `lagrange_loop_repos` names `demo` and `other`
- **WHEN** the play writes `lagrange-health.service`
- **THEN** its command passes `--mirrors` with the mirrors of `demo` and `other`, joined by `:`

## REMOVED Requirements

### Requirement: `coding-loop/FR-1980` - a loop prepush runs every suite lane

**Reason**: the loop runs no full proof (owner, 2026-12-13); its finish gate is `precommit`, which this requirement never covered.

**Migration**: the host's check runs every suite lane past a red one (`lagrange-prepush` sets `GATEHOUSE_KEEP_GOING=1` for every proof, `testing/FR-1832`, `deployment/FR-9340`).
