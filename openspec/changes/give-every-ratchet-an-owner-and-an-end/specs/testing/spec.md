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
