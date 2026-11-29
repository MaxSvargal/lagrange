## ADDED Requirements

### Requirement: `coding-loop/FR-1889` - the queue refuses an entry whose tip has no green lane-ready record

The lane gate on the check host SHALL offer a gate `lane-ready` that runs `affected`, `sobelow`, `package_surface`, the api snapshot and `openspec.check` on the lane tip and records one row keyed by the tip's tree, with the result and the failed step names. The land queue SHALL refuse to add an entry whose tip's tree has no green `lane-ready` row, naming the missing or red steps.

#### Scenario: a green run is recorded {#coding-loop/FR-1889/S1}
- **GIVEN** a lane tip whose five steps are green
- **WHEN** `lane-ready` runs on it
- **THEN** one row names the tip's tree with result green

#### Scenario: a red step blocks the queue {#coding-loop/FR-1889/S2}
- **GIVEN** a lane tip whose `sobelow` step is red
- **WHEN** `lane-ready` runs and the entry is added
- **THEN** the row is red naming `sobelow` and the queue refuses the entry naming it

#### Scenario: no record blocks the queue {#coding-loop/FR-1889/S3}
- **GIVEN** a lane tip with no `lane-ready` row
- **WHEN** the entry is added
- **THEN** the queue refuses it and adds nothing
