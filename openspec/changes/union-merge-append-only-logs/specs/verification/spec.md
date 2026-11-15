## ADDED Requirements

### Requirement: `verification/FR-1292` - a declared append-only log merges by union

A product SHALL declare its append-only logs under `append_only:` in
`.gatehouse.exs`. A check SHALL fail for each tracked file that matches a
declared log and whose `git check-attr merge` value is not `union`,
naming the file and the `.gitattributes` line to add. A generated product
SHALL ship `.gitattributes` lines with `merge=union` for each log its
`.gatehouse.exs` declares.

#### Scenario: a declared log without the attribute {#verification/FR-1292/S1}
- **GIVEN** a repository that declares `docs/agents/measurements.md` append-only and tracks it with no `merge` attribute
- **WHEN** the check runs
- **THEN** it fails naming the file and the line `docs/agents/measurements.md merge=union`

#### Scenario: two lanes append to one log {#verification/FR-1292/S2}
- **GIVEN** a generated product and two branches that each append a row to `docs/agents/measurements.md`
- **WHEN** one branch is merged into the other
- **THEN** the merge stops on no conflict and the file holds both rows
