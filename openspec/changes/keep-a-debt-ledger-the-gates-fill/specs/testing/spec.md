## ADDED Requirements

### Requirement: `testing/FR-1439` - one debt ledger filled from what the gates read

The platform SHALL compute the repository's debt entries from their sources at each read: quarantine tags, skip tags, TODO comments, exclusions, debt ratchet rows, blocked and measurement tasks of approved changes, open parks, test files over the slow threshold, pins behind their upstream, and manual rows. Each entry SHALL hold what, where, origin, a cost as a metric and a value, an expiry and a closing change, each null when its source gives none. A manual row that a source also yields SHALL be named as a duplicate.

#### Scenario: a quarantine tag {#testing/FR-1439/S1}
- **GIVEN** a test tagged `quarantine: {"fix-x", ~D[2026-11-10]}`
- **WHEN** the entries are read
- **THEN** one entry has origin `quarantine`, metric `unguarded_tests`, cost 1, expiry 2026-11-24 and closing `fix-x`

#### Scenario: an annotated TODO and an open measurement task {#testing/FR-1439/S2}
- **GIVEN** a file with `# TODO tidy  debt: fix-x 2026-12-01` and an approved change with an open `{no-behavior: measurement}` task 2.1
- **WHEN** the entries are read
- **THEN** one entry has origin `todo`, expiry 2026-12-01 and closing `fix-x`, and one has origin `measurement`, where `CHANGE/2.1` and closing the change

#### Scenario: a slow test file {#testing/FR-1439/S3}
- **GIVEN** a `time.ceiling` row `median:test/a_test.exs 14000` and a slow threshold of 10000
- **WHEN** the entries are read
- **THEN** one entry has origin `slow_test`, metric `slow_ms` and cost 4000

#### Scenario: a manual duplicate {#testing/FR-1439/S4}
- **GIVEN** a manual row whose where is the quarantined test of S1
- **WHEN** the entries are read
- **THEN** the manual row is named as a duplicate of the quarantine entry

### Requirement: `testing/FR-1440` - a new marker needs its debt annotation

The precommit step `debt_markers` SHALL refuse each line the work adds that holds a TODO, FIXME, XXX or HACK comment, a skip tag, or a check exclusion, unless that line or the line above holds `debt: CLOSING DATE` naming an open change or a handle and a date after today. A line that was there before the work SHALL NOT be judged.

#### Scenario: an unannotated skip {#testing/FR-1440/S1}
- **GIVEN** work that adds `@tag :skip` above a test
- **WHEN** `debt_markers` runs
- **THEN** it fails naming the file, the line and the missing annotation

#### Scenario: an annotated TODO {#testing/FR-1440/S2}
- **GIVEN** work that adds `# TODO split  debt: fix-x 2026-12-01` with change `fix-x` open
- **WHEN** `debt_markers` runs
- **THEN** it passes

#### Scenario: a closed or past annotation {#testing/FR-1440/S3}
- **GIVEN** work that adds one marker annotated with a change that does not exist and one annotated with a past date
- **WHEN** `debt_markers` runs
- **THEN** it fails with two findings, one naming the unknown change and one the past date

#### Scenario: an old marker {#testing/FR-1440/S4}
- **GIVEN** a committed unannotated `# TODO` and work that edits another line of the same file
- **WHEN** `debt_markers` runs
- **THEN** it passes

### Requirement: `testing/FR-1441` - a debt budget, a trend and due work

`mix gatehouse.debt` SHALL print the entries with their cost per metric, the count against the configured budget, the expired entries and the count now, 7 and 28 days ago, and SHALL append one `debt_total` journal event per UTC day. `mix gatehouse.debt due --write` SHALL write one draft change with `priority: 0` holding one task per expired entry and, when the count is over the budget, per costliest entry until the rest fits. Both SHALL exit 0 whatever the ledger holds.

#### Scenario: over the budget {#testing/FR-1441/S1}
- **GIVEN** a budget of 2 and three entries, none expired, with costs 5, 1 and 3 in one metric
- **WHEN** `mix gatehouse.debt due --write` runs
- **THEN** it writes a draft with `priority: 0` and one task, for the entry of cost 5

#### Scenario: one total per day {#testing/FR-1441/S2}
- **GIVEN** a journal with no `debt_total` event today
- **WHEN** `mix gatehouse.debt` runs twice
- **THEN** the journal holds one `debt_total` event for today

#### Scenario: never a failure {#testing/FR-1441/S3}
- **GIVEN** expired entries and a count over the budget
- **WHEN** `mix gatehouse.debt` and `mix gatehouse.debt due` run
- **THEN** both exit 0
