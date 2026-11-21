## ADDED Requirements

### Requirement: `verification/FR-1365` - the reachability gate checks a lane's own targets at the commit gate

For a product with reachability configured, the commit gate and the
hand-back SHALL run the reachability gate in an incremental mode whose
targets are the actions declared in, and the entry points defined in,
modules whose source files the diff against the base touches, the callees
of every function the diff changes or deletes, and the rows the diff adds
or edits. It SHALL report for those targets the findings the full walk
reports, in the same words. Past 60 seconds it SHALL stop and report
`skipped: budget` without failing. `mix prepush` and the landing run SHALL
keep the full walk.

#### Scenario: a new unreachable action fails the lane's commit {#verification/FR-1365/S1}
- **GIVEN** a product with reachability configured and a lane whose diff adds action `archive` to a resource with no screen, caller or row
- **WHEN** the lane's commit gate runs
- **THEN** the reachability step fails naming the resource and `archive` with the finding the full walk gives

#### Scenario: an untouched module is not re-proven {#verification/FR-1365/S2}
- **GIVEN** a base with one unreachable action in module `M` covered by no row, and a lane whose diff touches only module `N`
- **WHEN** the lane's commit gate runs
- **THEN** the reachability step passes and names nothing in `M`
