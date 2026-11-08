## ADDED Requirements

### Requirement: `testing/FR-1113` - a precommit the tree already passed is not run again on commit

A green `mix precommit` SHALL append a `precommit` verdict, `status` `ok`, to
the verdict record of `testing/FR-1033`, keyed by the hash of the working tree
it checked (`Gatehouse.Gates.tree_hash/1`), and SHALL append none when the
run fails or when the working tree is not that tree after the run. After a
commit, the commit gate SHALL treat the tree of the commit as passed, print
`precommit: passed on tree <short>` and start no run, when the record holds a
green `precommit` verdict on that tree and no tracked file differs from the
index; in every other case it SHALL run precommit as it does without a verdict.
`mix precommit` itself SHALL do the same before running a step: when the
record holds a green `precommit` verdict on the current working-tree hash and
neither `--all` nor `--base` is given, it SHALL print
`precommit: passed on tree <short>, nothing to rerun`, run no step and exit 0;
with a red verdict, no verdict, `--all` or `--base` it SHALL run.

#### Scenario: the same tree skips {#testing/FR-1113/S1}
- **GIVEN** a green `mix precommit` recorded on the staged tree
- **WHEN** that tree is committed and the commit gate's PostToolUse hook runs
- **THEN** it prints `precommit: passed on tree <short>` and starts no precommit run

#### Scenario: an extra staged edit reruns {#testing/FR-1113/S2}
- **GIVEN** a green `mix precommit` recorded on a tree, and a further file staged after it
- **WHEN** the commit is made and the hook runs
- **THEN** the commit's tree has no verdict and precommit runs

#### Scenario: an unstaged tracked edit reruns {#testing/FR-1113/S3}
- **GIVEN** a green `mix precommit` recorded on the staged tree, and a tracked file edited without staging
- **WHEN** the staged tree is committed and the hook runs
- **THEN** it prints no `passed on tree` line and precommit runs

#### Scenario: a failed precommit records nothing {#testing/FR-1113/S4}
- **WHEN** `mix precommit` fails a step, or a step changes the working tree
- **THEN** the verdict record holds no row for the tree

#### Scenario: precommit returns early on a passed tree {#testing/FR-1113/S5}
- **GIVEN** a green `mix precommit` recorded on the working tree
- **WHEN** `mix precommit` runs again on the same tree, with no `--all`
- **THEN** it prints `precommit: passed on tree <short>, nothing to rerun`, runs no step and exits 0, while `--all` or a red verdict on the tree runs every step
