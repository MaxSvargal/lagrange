## ADDED Requirements

### Requirement: `testing/FR-9158` - `mix gatehouse.passed precommit` reads the green precommit of the commit's tree

`mix gatehouse.passed precommit C` SHALL exit 0 when the last `precommit` verdict of the tree of C in the verdict record (`testing/FR-1033`) has status `ok`, when the `precommit` ledger holds a row for C (`testing/FR-940`, `testing/FR-1411`), or when a recorded `prepush` pass of C exists, and SHALL name which of them it read. A last verdict that is not `ok`, a verdict of another tree, or none of the three SHALL exit 1 with the message of `testing/FR-940` or `testing/FR-1226`. `mix gatehouse.passed prepush C` SHALL read only the `prepush` record.

#### Scenario: a green verdict on the pushed tree {#testing/FR-9158/S1}
- **GIVEN** a commit C with no record, then a green `precommit` verdict on C's tree, then a red one after it
- **WHEN** `mix gatehouse.passed precommit C` runs after each
- **THEN** it exits 1, then 0 naming the green verdict, then 1

#### Scenario: a verdict of another tree {#testing/FR-9158/S2}
- **GIVEN** a green `precommit` verdict on a working tree that differs from C's tree
- **WHEN** `mix gatehouse.passed precommit C` runs
- **THEN** it exits 1

#### Scenario: a prepush pass counts for precommit, not the reverse {#testing/FR-9158/S3}
- **GIVEN** a recorded `prepush` pass of C and no `precommit` verdict, then a green `precommit` verdict on C's tree and no `prepush` pass
- **WHEN** `mix gatehouse.passed precommit C` runs on the first, and `mix gatehouse.passed prepush C` on the second
- **THEN** the first exits 0 and the second exits 1

## MODIFIED Requirements

### Requirement: `testing/FR-1190` - the hooks come from gatehouse, and a push to main reads the landing's precommit record

The repository's git hooks SHALL be the ones under `packages/gatehouse/priv/githooks`, named by `core.hooksPath`, and the repository SHALL keep no other hook directory. The `pre-push` hook SHALL, for a push that updates `refs/heads/main` or `refs/heads/master` to a commit, run `mix gatehouse.passed precommit <sha>`, which reads the green precommit the landing recorded on that tree (`testing/FR-9158`, `coding-loop/FR-249`) and runs no suite. When the pushed range from the remote's head deletes or renames a `packages/<name>/mix.exs`, it SHALL instead run `mix gatehouse.passed prepush <sha>`, since only the prepush's canary step proves `testing/FR-1043`. It SHALL NOT wait on, run or read the whole proof of `main` otherwise: that proof runs after the push (`deployment/FR-295`), and its red files a repair item (`coding-loop/FR-238`) and refuses no push. For a push that updates or deletes any other ref under `refs/heads/` or `refs/tags/` it SHALL run `mix openspec.check`, and for a push of only other refs it SHALL run nothing and exit 0. Its exit status SHALL be that of the first command that fails.

#### Scenario: a landed push to main reads the precommit record {#testing/FR-1190/S1}
- **GIVEN** a repository whose head has a recorded green precommit and no prepush pass
- **WHEN** the hook receives a push of that head to `refs/heads/main` or `refs/heads/master`
- **THEN** `mix gatehouse.passed precommit` runs, no `mix prepush`, `mix precommit` or `mix gatehouse.passed prepush` runs, and the hook exits 0

#### Scenario: a failed check refuses the push {#testing/FR-1190/S2}
- **GIVEN** `mix openspec.check` exits 1, and a head with no recorded precommit
- **WHEN** the hook receives a push to another branch, and a push of that head to `refs/heads/main`
- **THEN** the hook exits 1 both times

#### Scenario: one hook source {#testing/FR-1190/S3}
- **GIVEN** the repository after `mix lagrange.setup` or a fresh clone's install
- **WHEN** `git config core.hooksPath` is read and the tree is listed
- **THEN** it names `packages/gatehouse/priv/githooks`, which holds `commit-msg`, `pre-commit` and `pre-push`, and no `.githooks/` directory exists

#### Scenario: a push of only claim refs runs no check {#testing/FR-1190/S4}
- **GIVEN** `mix openspec.check` would exit 1
- **WHEN** the hook receives a push of only `refs/ids/testing/FR-1` or `refs/claims/x`
- **THEN** no `mix` command runs and the hook exits 0, while a push of a tag in the same repository runs `mix openspec.check`

#### Scenario: a range that removes a package reads the prepush pass {#testing/FR-1190/S5}
- **GIVEN** a remote main at B holding `packages/old/mix.exs`, a head that only edits a file of it, a head that renames `packages/old` to `packages/new`, and a head that deletes it
- **WHEN** the hook receives a push of each to `refs/heads/main` over the one before, and the last as a new branch with an all-zero remote sha
- **THEN** the edit and the new branch run `mix gatehouse.passed precommit`, and the rename and the deletion run `mix gatehouse.passed prepush`

### Requirement: `testing/FR-1286` - a gate defined as a mix alias records its pass or the check names the missing step

For each gate that the trunk pre-push hook reads with `mix gatehouse.passed GATE`, `precommit` and `prepush` (`testing/FR-1190`), `mix gatehouse.alias.check` SHALL resolve the gate's mix alias in the product's `mix.exs`. When the gate is an alias list whose last element is not `gatehouse.passed.record GATE`, or is a single string or function, the check SHALL fail naming the product, the alias, the gate and the line to add. A gate that Gatehouse runs itself is out of scope. `mix precommit` of a product SHALL run the check as a step, and the pre-push hook's refusal for a gate with no record SHALL name the same missing step.

#### Scenario: a prepush alias without the record step fails {#testing/FR-1286/S1}
- **GIVEN** a fixture product whose `prepush` alias is `["test", "format --check-formatted"]`
- **WHEN** `mix gatehouse.alias.check` runs
- **THEN** it exits 1 and its text names `prepush` and `gatehouse.passed.record prepush`

#### Scenario: an alias that ends with the record passes {#testing/FR-1286/S2}
- **GIVEN** the same alias ending with `"gatehouse.passed.record prepush"`
- **WHEN** the check runs
- **THEN** it exits 0

#### Scenario: a record in the middle fails {#testing/FR-1286/S3}
- **GIVEN** an alias with `gatehouse.passed.record prepush` followed by another step
- **WHEN** the check runs
- **THEN** it exits 1, because a step after the record can still fail a tree the record called green

#### Scenario: the hook names the cause {#testing/FR-1286/S4}
- **GIVEN** a push to `main` whose head has no recorded pass of a gate the hook reads, in a product that defines that gate as an alias
- **WHEN** the pre-push hook runs
- **THEN** its refusal names the alias gate and the `gatehouse.passed.record` step, not only the missing file

#### Scenario: a precommit alias without the record step fails {#testing/FR-1286/S5}
- **GIVEN** a fixture product whose `precommit` alias is `["compile", "test"]`, then the same alias ending with `"gatehouse.passed.record precommit"`
- **WHEN** `mix gatehouse.alias.check` runs on each
- **THEN** the first exits 1 naming the `precommit` alias and `gatehouse.passed.record precommit`, and the second exits 0

## RENAMED Requirements

- FROM: `### Requirement: `testing/FR-1190` - the hooks come from gatehouse, and a push to main reads the landing's prepush record`
- TO: `### Requirement: `testing/FR-1190` - the hooks come from gatehouse, and a push to main reads the landing's precommit record`
