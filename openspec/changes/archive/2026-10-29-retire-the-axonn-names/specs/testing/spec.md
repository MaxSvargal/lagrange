## ADDED Requirements

### Requirement: `testing/FR-309` — the framework tree names no old product

`mix precommit` SHALL fail on a line under `packages/` or `ops/` that says
`axonn`, in any case, unless the line is in a CHANGELOG or a row of
`ops/baselines/old_names.tsv` covers it. Each row names a path glob, a
pattern and the reason the name stays.

#### Scenario: a new old name fails the gate {#testing/FR-309/S1}
- **WHEN** a package file gains a line naming `AXONN_NEW_KNOB`
- **THEN** the `source_rules` step reports that file and line

#### Scenario: an allowlisted name passes {#testing/FR-309/S2}
- **WHEN** a row covers a line's path and pattern
- **THEN** the step reports nothing for it
