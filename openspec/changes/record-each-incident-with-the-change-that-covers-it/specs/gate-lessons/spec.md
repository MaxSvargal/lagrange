## ADDED Requirements

### Requirement: `verification/FR-1366` - an incident is a ledger row with its cause and its covering requirement

`mix lagrange.lessons add SYMPTOM --source incident --cause CAUSE --cost MIN` SHALL append one row to `openspec/lessons.tsv` dated today, with source `incident`, requirement `-` and status `open`. Its signature SHALL be `incident[KIND:SUBJECT]: SYMPTOM; cause: CAUSE` when `--item KIND:SUBJECT` is given and `incident: SYMPTOM; cause: CAUSE` otherwise, with SYMPTOM and CAUSE scrubbed as journal signatures are and `KIND:SUBJECT` written as given. The task SHALL refuse an `incident` row without `--cause`, and a `KIND:SUBJECT` that does not match `[a-z_]+:[A-Za-z0-9._-]+`, writing nothing. With `--covers ID` the row SHALL name requirement `ID`. When `--covers` and `--item` are both given and no `incident` row of the ledger has that item, the task SHALL refuse and print the uncovered incidents. No row SHALL be edited; an incident's state SHALL be its newest row.

#### Scenario: an incident from a loop item {#verification/FR-1366/S1}
- **GIVEN** a ledger with no `incident` row
- **WHEN** `mix lagrange.lessons add "task starts, no commit" --source incident --cause "commit-msg refuses the subject" --cost 240 --item no_output:resher` runs
- **THEN** one row is appended with signature `incident[no_output:resher]: task starts, no commit; cause: commit-msg refuses the subject`, source `incident`, cost 240, requirement `-` and status `open`

#### Scenario: covered by a later row {#verification/FR-1366/S2}
- **GIVEN** the row of S1
- **WHEN** the same command runs with `--covers coding-loop/FR-578` added
- **THEN** a second row with requirement `coding-loop/FR-578` is appended, the first row is unchanged, and the incident reads covered

#### Scenario: no cause {#verification/FR-1366/S3}
- **WHEN** `mix lagrange.lessons add "red train" --source incident --cost 30` runs
- **THEN** it exits non-zero naming `--cause` and `openspec/lessons.tsv` is unchanged

#### Scenario: covering an item that was never recorded {#verification/FR-1366/S4}
- **GIVEN** the row of S1 only
- **WHEN** `mix lagrange.lessons add "slots full" --source incident --cause "constant pool" --cost 60 --item stall:lagrange --covers coding-loop/FR-581` runs
- **THEN** it exits non-zero, prints the uncovered incident of S1, and `openspec/lessons.tsv` is unchanged

### Requirement: `verification/FR-1367` - uncovered incidents are listed first and a covering requirement resolves

`mix lagrange.lessons` SHALL print `uncovered incidents:` before any other section, with one line per incident whose newest row names requirement `-`, oldest first, giving its signature and its age in hours, or `uncovered incidents: none`. A covered incident SHALL print its requirement and the name of the change, open or archived, or the living spec that holds it. `mix openspec.check` SHALL fail an `incident` row whose requirement no living spec, open change or archived change holds, naming the row's date and requirement. An `incident` row with requirement `-` SHALL NOT be a finding of `mix openspec.check`.

#### Scenario: the gap prints first {#verification/FR-1367/S1}
- **GIVEN** a ledger with a `recurred` signature, an incident from 30 hours ago with no requirement, and an incident covered by `coding-loop/FR-578`, which the open change `raise-an-item-when-running-loops-commit-nothing` holds
- **WHEN** `mix lagrange.lessons` runs
- **THEN** the first section is `uncovered incidents:` with one line for the 30-hour incident, the recurred signature prints after it, and the covered incident prints `coding-loop/FR-578` and `raise-an-item-when-running-loops-commit-nothing`

#### Scenario: a covering requirement nobody holds {#verification/FR-1367/S2}
- **GIVEN** an `incident` row naming `coding-loop/FR-9999`, which no spec or change holds
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the row's date and `coding-loop/FR-9999`

#### Scenario: an uncovered incident passes the check {#verification/FR-1367/S3}
- **GIVEN** an `incident` row with requirement `-` dated three days ago
- **WHEN** `mix openspec.check` runs
- **THEN** it reports no finding for the row
