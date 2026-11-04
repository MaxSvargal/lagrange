## ADDED Requirements

### Requirement: `engine/FR-549` — a failed bulk write names its cause

A platform bulk create, update or destroy that fails SHALL surface the errors that failed it, so the warning or error it leads to names the action and the cause. The gate SHALL fail package code whose bulk operation does not ask for its errors.

#### Scenario: a lease renew that fails {#engine/FR-549/S1}
- **GIVEN** a running stage whose lease renew update is refused by a validation
- **WHEN** the lease process renews
- **THEN** the warning names the renew action and the validation's message, and does not read "no errors were produced"

#### Scenario: a bulk call that drops its errors {#engine/FR-549/S2}
- **WHEN** package code runs a bulk operation without asking for its errors
- **THEN** the gate fails naming the file and line

### Requirement: `engine/FR-550` — a NUL byte does not drop a run event or a manifest

Writing a run event or a stage manifest SHALL store a value whose strings hold NUL by replacing each NUL with U+FFFD, in keys and values at any depth, and SHALL NOT drop the row for it.

#### Scenario: a transcript line with NUL {#engine/FR-550/S1}
- **GIVEN** harness output whose text holds a NUL byte
- **WHEN** it is emitted as a run event
- **THEN** the event is stored with U+FFFD where the NUL was, and the next event takes the next sequence number

#### Scenario: a manifest with NUL {#engine/FR-550/S2}
- **GIVEN** a reported model name holding a NUL byte
- **WHEN** the stage records its manifest
- **THEN** the manifest is stored, and its digest is the digest of the stored value

#### Scenario: any nested value {#engine/FR-550/S3}
- **GIVEN** a generated nested map of strings, lists and maps with NUL bytes at random positions
- **WHEN** it is emitted as a run event payload
- **THEN** reading the event back gives the same structure with each NUL replaced by U+FFFD and nothing else changed
