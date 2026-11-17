## ADDED Requirements

### Requirement: `testing/FR-1320` — a package keeps an old name only for a kept reason

A row of `ops/baselines/old_names.tsv` whose glob reaches a path under
`packages/` SHALL give a reason that starts with `persisted:`, `window:`,
`generated-app contract:`, `upgrade:`, `not a read:` or `copyright`, and
`mix precommit` SHALL fail any other such row, naming its line in the
allowlist.

#### Scenario: a fixture row in a package is refused {#testing/FR-1320/S1}
- **WHEN** a row covers `packages/pkg/test/**` with the reason `test fixture: a sample name`
- **THEN** the `source_rules` step reports that row by its line in the allowlist

#### Scenario: a kept reason passes {#testing/FR-1320/S2}
- **WHEN** one row covers `packages/pkg/priv/repo/migrations/**` with a `persisted:` reason and another covers `docs/**` with a `reference:` reason
- **THEN** the step reports neither row
