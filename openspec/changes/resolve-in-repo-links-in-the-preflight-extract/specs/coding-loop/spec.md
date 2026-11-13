## ADDED Requirements

### Requirement: `coding-loop/FR-386` - the preflight extract resolves links that point inside the repository

The extract of `coding-loop/FR-315` SHALL hold, from the same commit, the
target of every symbolic link under `openspec/` that points inside the
repository, so that a change validates in the extract as it does in a full
checkout. A link whose target lies outside the repository SHALL NOT be
followed. A refusal from `openspec validate --strict` SHALL carry its first
finding on its first line, after "fails openspec validate --strict:".

#### Scenario: a schema behind a link validates {#coding-loop/FR-386/S1}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a schema directory elsewhere in the repository, and a change that uses a schema from it
- **WHEN** the preflight runs for the change with the real `openspec` validation
- **THEN** it returns no reason

#### Scenario: a link outside the repository is not followed {#coding-loop/FR-386/S2}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a path outside the repository
- **WHEN** the preflight builds its extract
- **THEN** nothing outside the repository is copied into the extract

#### Scenario: the first finding is on the first line {#coding-loop/FR-386/S3}
- **GIVEN** a change that fails validation with a finding
- **WHEN** the preflight refuses it
- **THEN** the reason's first line holds "fails openspec validate --strict:" followed by the first finding
