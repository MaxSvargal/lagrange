## MODIFIED Requirements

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
build, fork commit and actor. With `--all` it SHALL run every check
over every open change, archived change and spec. With a red verdict,
no verdict, another check build, fork commit or actor it SHALL run
every check, except that a check which declares `paths:` and whose
`testing/FR-1186` content key holds a recorded pass SHALL be reported
passed earlier. `mix prepush` SHALL run `mix openspec.check`, and
`mix prepush --all` SHALL run `mix openspec.check --all`.

#### Scenario: a second run on the same tree runs nothing {#testing/FR-1172/S1}
- **GIVEN** a green `mix openspec.check` recorded on the working tree
- **WHEN** `mix openspec.check` runs again on the same tree with no `--all`
- **THEN** it prints `openspec.check: passed on tree <short>, nothing to rerun`, runs no check and exits 0

#### Scenario: an edit, a failure or --all runs every check {#testing/FR-1172/S2}
- **GIVEN** a green `mix openspec.check` recorded on a tree
- **WHEN** a change's `tasks.md` is edited, or `--all` is given, or the last verdict on the tree is red or names another check build, fork commit or actor
- **THEN** every check runs that declares no `paths:` or whose content key holds no pass (every check under `--all`), and a run whose check fails appends no verdict

#### Scenario: a broken change outside the diff still fails {#testing/FR-1172/S3}
- **GIVEN** a branch whose diff touches one change, and another open change, untouched by the diff, that holds a file no change may hold, and a green `openspec.check` verdict recorded on the tree
- **WHEN** `mix openspec.check --all` runs, as `mix prepush --all` runs it
- **THEN** it fails naming the other change's file
