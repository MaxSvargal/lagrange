## MODIFIED Requirements

### Requirement: `testing/FR-1112` - a push to main runs the process check, then precommit, and reads no prepush record

The repository's `.githooks/pre-push` SHALL run `mix openspec.check` for a push that updates or deletes any ref under `refs/heads/` or `refs/tags/`, and SHALL run nothing and exit 0 for a push of only other refs. For a push that updates `refs/heads/main` or `refs/heads/master` to a commit, it SHALL then run `mix precommit`, which returns at once on a tree that already passed (`testing/FR-1113`). It SHALL NOT run `mix gatehouse.passed` or `mix prepush`. Its exit status SHALL be that of the first command that fails.

#### Scenario: a push to main runs openspec.check, then precommit {#testing/FR-1112/S1}
- **GIVEN** a repository whose head has no recorded prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main`
- **THEN** `mix openspec.check` runs, then `mix precommit`, no `gatehouse.passed` or `prepush` runs, and the hook exits 0

#### Scenario: a failed check refuses the push {#testing/FR-1112/S2}
- **GIVEN** `mix openspec.check` exits 1
- **WHEN** the hook receives a push to `refs/heads/main` or to another branch
- **THEN** the hook exits 1, and `mix precommit` does not run

#### Scenario: other pushes and deletions skip precommit; a red precommit refuses main {#testing/FR-1112/S3}
- **GIVEN** `mix openspec.check` passes
- **WHEN** the hook receives a push to another branch, or a deletion of `main`, or a push to `main` while `mix precommit` exits 1
- **THEN** the first two run no `mix precommit` and exit 0, and the third exits 1

#### Scenario: a push of only claim refs runs no check {#testing/FR-1112/S4}
- **GIVEN** `mix openspec.check` would exit 1
- **WHEN** the hook receives a push of only `refs/ids/testing/FR-1` or `refs/claims/x`
- **THEN** no `mix` command runs and the hook exits 0, while a push of a tag in the same repository runs `mix openspec.check`
