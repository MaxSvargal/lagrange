## ADDED Requirements

### Requirement: `verification/FR-1591` - an escaped defect is filed as a defect record

A change request SHALL accept the signature `defect` with four fields: `Found at:` (one of `staging`, `owner`, `production`, `test`, `gate`, `probe`), `Introduced by:` (a change name and a commit), `Stage missed:` (one of `task-fault`, `test`, `review`, `gate`, `none`) and `Class:` (one of `access`, `data`, `ui`, `integration`, `performance`, `test-infra`, `gate-tooling`, `other`). The openspec check SHALL refuse a defect record with a field missing, a value outside its list, or an `Introduced by:` commit that does not resolve in the repository, naming the file and the field.

#### Scenario: a complete defect record passes {#verification/FR-1591/S1}
- **GIVEN** a change's `scr/004-department-accepts-another-companys-schedule.md` with `Signature: defect`, `Found at: probe`, `Introduced by: 10-create-company-structure aebdf05d`, `Stage missed: task-fault` and `Class: access`, where `aebdf05d` resolves
- **WHEN** the openspec check runs
- **THEN** it reports no finding for the file

#### Scenario: a record without its class is refused {#verification/FR-1591/S2}
- **GIVEN** the record of S1 without its `Class:` line
- **WHEN** the openspec check runs
- **THEN** it fails naming the file and `Class:`

#### Scenario: an unknown introducing commit is refused {#verification/FR-1591/S3}
- **GIVEN** the record of S1 whose `Introduced by:` commit does not resolve
- **WHEN** the openspec check runs
- **THEN** it fails naming the file and the commit

### Requirement: `verification/FR-1592` - a fix commit names the escape it fixes

A commit MAY carry `Escape-of: <sha>` naming the commit that introduced the defect it fixes, and then SHALL carry `Caught-by: <where>` with a value from the `Found at:` list of `verification/FR-1591`. The commit-message rule SHALL refuse a commit with one of the two trailers and not the other, an `Escape-of:` value that is not a commit and an ancestor of the commit being made, and a `Caught-by:` value outside the list, each refusal with its fix line. `mix gatehouse.openspec.task_commit` SHALL accept both trailers through `--trailer`.

#### Scenario: a fix with both trailers is committed {#verification/FR-1592/S1}
- **GIVEN** a repository whose history holds commit `A`, and a staged fix
- **WHEN** it is committed with `Escape-of: A` and `Caught-by: probe`
- **THEN** the commit is made

#### Scenario: an escape without its stage is refused {#verification/FR-1592/S2}
- **WHEN** a commit carries `Escape-of: A` and no `Caught-by:`
- **THEN** the commit-message rule refuses it, naming `Caught-by:` and its fix line

#### Scenario: an escape of a commit off the history is refused {#verification/FR-1592/S3}
- **GIVEN** a commit `B` on another branch only
- **WHEN** a commit carries `Escape-of: B` and `Caught-by: owner`
- **THEN** the commit-message rule refuses it, naming `B` as not an ancestor

#### Scenario: a task commit takes both trailers {#verification/FR-1592/S4}
- **WHEN** `mix gatehouse.openspec.task_commit CHANGE TASK --trailer "Escape-of: A" --trailer "Caught-by: staging"` runs on a ticked task
- **THEN** the commit carries both trailers after `Change:` and `Task:`

### Requirement: `verification/FR-1593` - the weekly report counts escapes by class and stage

`mix gatehouse.metrics` SHALL print an escapes table for its week: each commit on the base's first-parent history in the week that carries `Escape-of:`, joined with the defect record whose `Introduced by:` names the same commit. The table SHALL count the escapes by class and by stage missed, SHALL show four weeks of counts per class, SHALL count an escape with no defect record as `unclassified` and name its fix commit, and SHALL name each escape whose fix commit has no row in the review benchmark corpus. `--json` SHALL carry the same figures. The report SHALL exit 0 whatever it counts.

#### Scenario: escapes are counted by class and stage {#verification/FR-1593/S1}
- **GIVEN** a fixture base with three fix commits in the week carrying `Escape-of:`, two joined to `access` records with `Stage missed: task-fault` and `review`, one to a `data` record
- **WHEN** the report runs for the week
- **THEN** the escapes table reads `access 2`, `data 1`, and `task-fault 1`, `review 1` and the data record's stage `1`

#### Scenario: an escape with no record is unclassified and named {#verification/FR-1593/S2}
- **GIVEN** a fix commit with `Escape-of:` and no defect record naming its sha
- **WHEN** the report runs
- **THEN** it counts the escape as `unclassified` and names the fix commit on the data-quality line

#### Scenario: a rise in access escapes shows in the trend {#verification/FR-1593/S3}
- **GIVEN** access escapes of 0, 1, 1 and 3 in four consecutive weeks of the fixture
- **WHEN** the report runs for the fourth week
- **THEN** the access row of the trend reads `0 1 1 3`

#### Scenario: an escape missing from the review corpus is named {#verification/FR-1593/S4}
- **GIVEN** the fixture of S1 and a review corpus holding one of the three fix commits
- **WHEN** the report runs
- **THEN** it names the other two as not in the corpus
