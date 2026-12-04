## ADDED Requirements

### Requirement: `coding-loop/FR-1982` - the coder runs only focused tests

The coder brief and the coder's hook rules SHALL name `mix test` of the
test files the task edits or names as the coder's check, and SHALL NOT
tell the coder to run `mix gatehouse.affected`, `mix precommit` or `mix
prepush`; the runner's gate runs the affected selection.

#### Scenario: the brief {#coding-loop/FR-1982/S1}
- **GIVEN** a task whose text names `test/x_test.exs`
- **WHEN** the runner renders the coder brief
- **THEN** the brief names `mix test test/x_test.exs` and does not contain `gatehouse.affected`

### Requirement: `coding-loop/FR-1983` - the brief names the rules that stopped coders

The coder brief SHALL list each gate rule whose red ended a coder
attempt in the last 20 closed tasks of the product, each with its
one-line fix, at most 8 rules.

#### Scenario: a rule that stopped a coder {#coding-loop/FR-1983/S1}
- **GIVEN** two closed tasks whose first check failed on the `# Sync:` reason rule
- **WHEN** the next brief is rendered
- **THEN** it names that rule and its fix
