## MODIFIED Requirements

### Requirement: `testing/FR-309` — the framework tree names no old product

`mix precommit` SHALL fail on a tracked line that says `axonn`, in any case,
unless the line is in a CHANGELOG, in an OpenSpec change, or a row of `ops/baselines/old_names.tsv` covers it. Each row names a path glob, a
pattern and the reason the name stays.

#### Scenario: a new old name fails the gate {#testing/FR-309/S1}
- **WHEN** a package file gains a line naming `AXONN_NEW_KNOB`
- **THEN** the `source_rules` step reports that file and line

#### Scenario: an allowlisted name passes {#testing/FR-309/S2}
- **WHEN** a row covers a line's path and pattern
- **THEN** the step reports nothing for it

#### Scenario: a document is read too {#testing/FR-309/S3}
- **WHEN** a file under `docs/` or `openspec/specs/` gains a line naming `axonn`
- **THEN** the step reports that file and line

## ADDED Requirements

### Requirement: `testing/FR-919` — a row that covers nothing fails the gate

The `source_rules` gate step SHALL report a row of
`ops/baselines/old_names.tsv` that covers no tracked line, so a renamed value
cannot leave a row behind that would excuse its return.

#### Scenario: a dead row is reported {#testing/FR-919/S1}
- **WHEN** a row's glob and pattern match no line
- **THEN** the step reports that row by its line in the allowlist
