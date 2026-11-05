## ADDED Requirements

Reason (`testing/FR-931`): debt rows never end and limit rows get no room, so
ratchets either rot or break the next honest change; these requirements
replace the written rules about them.

### Requirement: `testing/FR-929` — allowed debt has an owner and an end

A row allowing a violation SHALL name an owner and an end date. The gate SHALL fail when a row is past its end date or lacks either field.

#### Scenario: a row past its date {#testing/FR-929/S1}
- **WHEN** the date is after a debt row's end date
- **THEN** the gate fails and names the row and its owner

#### Scenario: a row without an owner {#testing/FR-929/S2}
- **WHEN** a debt row has no owner
- **THEN** the gate fails and names the row

#### Scenario: a limit {#testing/FR-929/S3}
- **WHEN** a size limit row has no date
- **THEN** the gate passes

### Requirement: `testing/FR-930` — every ratchet falls the same way

A count below its row SHALL pass and print the lower row. A row whose subject no longer exists SHALL fail. Rewriting a row SHALL keep its owner and date. Each ratchet file's kind SHALL name an owner and, for a limit kind, a headroom count or `ratchet: :down`; a limit kind with neither SHALL fail. A write that lowers a limit row SHALL set it to the measure plus its kind's headroom, and never above the old row.

#### Scenario: a stale row {#testing/FR-930/S1}
- **WHEN** a row names a key that no longer exists, in any ratchet file
- **THEN** the gate fails and names the row

#### Scenario: rewriting a row {#testing/FR-930/S2}
- **WHEN** a write lowers a row's count
- **THEN** the row's owner and end date are unchanged

#### Scenario: a lowered limit keeps its headroom {#testing/FR-930/S3}
- **GIVEN** a limit kind with `headroom: 80`, a row of 1000 and a measure of 800
- **WHEN** a write lowers the row
- **THEN** the row reads 880, and with a measure of 950 the same write leaves it at 1000

### Requirement: `testing/FR-1025` — a warning nobody owns ends after fourteen days

A ceiling or baseline overflow that a gate reports SHALL carry the date it was first reported, written on its row by the gate's write path. An overflow whose row holds no such date SHALL count from the last commit that changed the row's file. When that date is more than 14 days past, set by `.gatehouse.exs`, and the row names no owner and end date, the gate SHALL fail naming the row, the date and the command that adds an owner. An overflow with an owner and an end date SHALL be debt under `testing/FR-929`. This requirement is the one exception for an overflow to `testing/FR-059`'s rule that an overflow never fails a gate.

#### Scenario: an old warning with no owner {#testing/FR-1025/S1}
- **GIVEN** `openspec/specs/platform/spec.md` over its bytes row, first reported 20 days ago, with no owner
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the row, the first reported date and the owner command

#### Scenario: a new warning {#testing/FR-1025/S2}
- **GIVEN** an overflow first reported 3 days ago with no owner
- **WHEN** the gate runs
- **THEN** it reports the overflow and does not fail

#### Scenario: an owned warning {#testing/FR-1025/S3}
- **GIVEN** an overflow first reported 20 days ago whose row names an owner and an end date in the future
- **WHEN** the gate runs
- **THEN** it reports the overflow and does not fail

#### Scenario: an undated warning in an old file {#testing/FR-1025/S5}
- **GIVEN** an overflow whose row holds no date, in a file last changed 30 days ago
- **WHEN** the gate runs
- **THEN** it fails naming the row and `mix gatehouse.fix`, which writes today's date

#### Scenario: a warning that ends {#testing/FR-1025/S4}
- **WHEN** a write finds the measure back under its row
- **THEN** the row loses its first reported date, and a later overflow starts a new date

## MODIFIED Requirements

### Requirement: `testing/FR-059` — a ceiling or baseline overflow is reported and never fails a gate

Every `*.ceiling` file and every `ops/baselines/*.tsv` file, with
`surface.baseline`, `docs/agents/rules.count` and the byte and unenforced
ceilings of the agent docs, holds a measured number. When a measure is over
its row or has no row, `precommit`, `prepush` and `mix openspec.check` SHALL
print it as a finding, SHALL end that step `warned`, and SHALL NOT fail the
gate for it. A reviewer reads the findings
and decides; a gate SHALL NOT block on a ceiling. The rows SHALL keep
recording the measure and SHALL fall when a gate writes them. A raised value
or a new row SHALL need no trailer, annotation or exempt row, and no count of
raising commits SHALL be checked.

A check that grades correctness SHALL keep failing: compile, format, credo,
tests, OpenSpec structure, telemetry declarations, the tier table, source
reads, framework subjects, forbidden domain edges, uncited or dangling doc
rules. A debt row past its end date or without an owner (`testing/FR-929`)
SHALL fail too: its date is a person's commitment, not a measure. An
overflow left unowned past its grace (`testing/FR-1025`) SHALL fail as
well.

#### Scenario: an app's counts over their rows are reported {#testing/FR-059/S1}
- **GIVEN** an app whose `slow` and `support_lines` rows are below their measured counts
- **WHEN** the product tests are checked
- **THEN** both findings are marked reported, the step ends `warned` without failing the gate, and the report names each count and row

#### Scenario: a package's counts over their rows are reported {#testing/FR-059/S2}
- **GIVEN** a package whose `lines` row is below its measured test lines
- **WHEN** the package tests are checked
- **THEN** the finding is marked reported, and the step ends `warned` without failing the gate

#### Scenario: a rule still fails {#testing/FR-059/S3}
- **GIVEN** a doc rule with no citation and an `(unenforced)` count over its ceiling
- **WHEN** `docs.rules` runs
- **THEN** the uncited rule is an error and the count is a printed note

#### Scenario: a domain edge over its baseline is reported {#testing/FR-059/S4}
- **GIVEN** an edge whose measured count is above its baseline row
- **WHEN** the domain graph is checked
- **THEN** the verdict is `warned` and the report names the edge as reported, not failing

#### Scenario: a raised value needs no reason {#testing/FR-059/S5}
- **WHEN** `mix openspec.check` lists its checks
- **THEN** neither "ratchet raises explained" nor "ratchet raise counts" is among them, and no `Ratchet-Raise:` trailer is read anywhere

#### Scenario: an expired debt row still fails {#testing/FR-059/S6}
- **GIVEN** a debt row whose end date has passed and a limit row below its measured count
- **WHEN** the gate runs
- **THEN** the debt row fails the step, and the limit row is only reported
