## ADDED Requirements

### Requirement: `testing/FR-1112` - a push to main runs the process check and reads no prepush record

The repository's `.githooks/pre-push` SHALL run `mix openspec.check` for a push of any ref, `main` and `master` included, and SHALL NOT run `mix gatehouse.passed` or `mix prepush`. Its exit status SHALL be the check's.

#### Scenario: a push to main runs openspec.check only {#testing/FR-1112/S1}
- **GIVEN** a repository whose head has no recorded prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main`
- **THEN** `mix openspec.check` runs once, no `gatehouse.passed` or `prepush` runs, and the hook exits 0

#### Scenario: a failed check refuses the push to main {#testing/FR-1112/S2}
- **GIVEN** `mix openspec.check` exits 1
- **WHEN** the hook receives a push to `refs/heads/main` or to another branch
- **THEN** the hook exits 1
