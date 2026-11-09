## ADDED Requirements

### Requirement: `testing/FR-1172` - a process check the tree already passed is not run again

A green `mix openspec.check` SHALL append an `openspec.check` verdict,
`status` `ok`, to the verdict record, keyed by the hash of the working
tree it checked (`Gatehouse.Gates.tree_hash/1`) and a hash of the
compiled modules the checks run from, and naming the commit where HEAD
left the base (`Gatehouse.Base.fork/2`) and the actor
(`Gatehouse.Actor.current/0`), and SHALL append none when a check
fails or when the working tree is not that tree after the run.
Before running a check, `mix openspec.check` SHALL print
`openspec.check: passed on tree <short>, nothing to rerun`, run no
check and exit 0 when the record's last `openspec.check` verdict on
the current working-tree hash is green and names the same check
build, fork commit and actor. With `--all`, a red verdict, no
verdict, another check build, fork commit or actor it SHALL run every
check over every open change, archived change and spec.
`mix prepush` SHALL run `mix openspec.check --all`.

#### Scenario: a second run on the same tree runs nothing {#testing/FR-1172/S1}
- **GIVEN** a green `mix openspec.check` recorded on the working tree
- **WHEN** `mix openspec.check` runs again on the same tree with no `--all`
- **THEN** it prints `openspec.check: passed on tree <short>, nothing to rerun`, runs no check and exits 0

#### Scenario: an edit, a failure or --all runs every check {#testing/FR-1172/S2}
- **GIVEN** a green `mix openspec.check` recorded on a tree
- **WHEN** a change's `tasks.md` is edited, or `--all` is given, or the last verdict on the tree is red or names another check build, fork commit or actor
- **THEN** every check runs, and a run whose check fails appends no verdict

#### Scenario: a broken change outside the diff still fails {#testing/FR-1172/S3}
- **GIVEN** a branch whose diff touches one change, and another open change, untouched by the diff, that holds a file no change may hold, and a green `openspec.check` verdict recorded on the tree
- **WHEN** `mix openspec.check --all` runs, as `mix prepush` runs it
- **THEN** it fails naming the other change's file

## MODIFIED Requirements

### Requirement: `testing/FR-1112` - a push to main runs the process check, then precommit, and reads no prepush record

The repository's `.githooks/pre-push` SHALL run `mix openspec.check --all` for a push that updates or deletes any ref under `refs/heads/` or `refs/tags/`, and SHALL run nothing and exit 0 for a push of only other refs. For a push that updates `refs/heads/main` or `refs/heads/master` to a commit, it SHALL then run `mix precommit`, which returns at once on a tree that already passed (`testing/FR-1113`). It SHALL NOT run `mix gatehouse.passed` or `mix prepush`. Its exit status SHALL be that of the first command that fails.

#### Scenario: a push to main runs openspec.check, then precommit {#testing/FR-1112/S1}
- **GIVEN** a repository whose head has no recorded prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main`
- **THEN** `mix openspec.check --all` runs, then `mix precommit`, no `gatehouse.passed` or `prepush` runs, and the hook exits 0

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
