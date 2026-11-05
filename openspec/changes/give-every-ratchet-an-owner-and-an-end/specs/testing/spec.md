## ADDED Requirements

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

A count below its row SHALL pass and print the lower row. A row whose subject no longer exists SHALL fail. Rewriting a row SHALL keep its owner and date.

#### Scenario: a stale row {#testing/FR-930/S1}
- **WHEN** a row names a key that no longer exists, in any ratchet file
- **THEN** the gate fails and names the row

#### Scenario: rewriting a row {#testing/FR-930/S2}
- **WHEN** a write lowers a row's count
- **THEN** the row's owner and end date are unchanged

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
