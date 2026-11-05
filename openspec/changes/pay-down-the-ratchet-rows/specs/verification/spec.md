## MODIFIED Requirements

### Requirement: `verification/FR-071` — every capability spec's size is reported against its byte ceiling

The spec check SHALL report a finding when an
`openspec/specs/<cap>/spec.md` is larger than its row in
`openspec/specs/bytes.ceiling`, or has no row, naming the file, its size
and its ceiling, and SHALL NOT fail for it (`testing/FR-059`). Its
`--write` SHALL lower a row to the file's size rounded up to the next
1000 bytes, as `--reset` writes it, when that is below the row, and
SHALL never raise one.

#### Scenario: a spec over its ceiling fails {#verification/FR-071/S1}
- **WHEN** `openspec/specs/billing/spec.md` grows past its row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, its size and its ceiling, and passes

#### Scenario: a new capability needs a row {#verification/FR-071/S2}
- **WHEN** a capability spec is added with no row in `bytes.ceiling`
- **THEN** the check reports a finding naming the file, and passes

#### Scenario: write only lowers {#verification/FR-071/S3}
- **WHEN** `--write` runs with one spec shrunk from a row of 9000 bytes to 7400 bytes and another grown
- **THEN** the shrunk spec's row falls to 8000 and the grown spec's row is unchanged

#### Scenario: write keeps the headroom reset gave {#verification/FR-071/S4}
- **GIVEN** a spec of 7400 bytes whose row `--reset` wrote as 8000
- **WHEN** `--write` runs with the spec unchanged
- **THEN** the row stays 8000

## ADDED Requirements

### Requirement: `verification/FR-1030` - a fixture's requirement ids are not counted as debt

The count of cited requirement ids that no spec holds (`testing/FR-298`)
SHALL NOT count an id whose namespace starts with `fixture-`. Such an id
SHALL be valid only in a file under a `test/` directory. Anywhere else,
the check SHALL fail naming the file and the id. Every other unheld id
SHALL count as before.

#### Scenario: a test fixture's id {#verification/FR-1030/S1}
- **GIVEN** a test under `packages/gatehouse_openspec/test/` that builds a spec tree citing `fixture-x/FR-1`
- **WHEN** the cited-ids check runs
- **THEN** no namespace's count includes `fixture-x/FR-1`, and the check passes

#### Scenario: a fixture id in library code {#verification/FR-1030/S2}
- **GIVEN** a module under `packages/lagrange_engine/lib/` that cites `fixture-x/FR-1`
- **WHEN** the cited-ids check runs
- **THEN** it fails naming the file and `fixture-x/FR-1`
