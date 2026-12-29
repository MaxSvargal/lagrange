## MODIFIED Requirements

### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline`, `docs/agents/rules.count` and the byte and unenforced
ceilings of the agent docs, holds a measured number. When a measure is over
its row or has no row, `precommit`, `prepush` and `mix openspec.check` SHALL
print it as a finding. `precommit` SHALL exit 0 for it. `prepush` and
`mix openspec.check` SHALL exit 0 for it while its step names an owner
change and a date that has not passed, and SHALL end the step as
`verification/FR-1176` says otherwise. A reviewer reads the findings and
decides; `precommit` SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, none fails the step, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported and the step passes

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is ok and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported

### Requirement: `testing/FR-085` — tests that enforce a declaration rule from outside are counted and only fall

A check SHALL list each test file that reads a module's DSL introspection
or scans source syntax to enforce a declaration rule and is not a
verifier's fixture test, against a baseline. A file not in the baseline
and a baseline row whose file no longer enforces a rule from outside
SHALL be reported. The check SHALL never fail `precommit`; in `prepush`
and `mix openspec.check` its report SHALL end as `verification/FR-1176`
says.

#### Scenario: a new rule test is reported {#testing/FR-085/S1}
- **WHEN** a new test file enforces a declaration rule by introspection and the baseline does not list it
- **THEN** the check reports the file and passes

#### Scenario: a moved rule leaves the baseline {#testing/FR-085/S2}
- **WHEN** a baselined file's rule moves into a verifier and the file is deleted
- **THEN** the check reports the stale row until it is removed, and passes
