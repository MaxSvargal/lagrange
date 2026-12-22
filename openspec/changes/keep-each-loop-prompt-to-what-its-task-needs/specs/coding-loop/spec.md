## MODIFIED Requirements

### Requirement: `coding-loop/FR-261` - a loop on main starts from main

The runner SHALL cut a loop's branches from the loop's base, or from the base's upstream when the local base and its upstream diverged, and the merge of a moved base before a turn (`coding-loop/FR-253`) SHALL merge that same ref. `refs/remotes/origin/green` SHALL NOT be a start point or a merged base, however old or new it is. The loop SHALL land on and diff against the base as before.

#### Scenario: a loop on main starts from main {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, another with the base `main`, and another with the commit of `main`
- **THEN** each coder's worktree holds the file of `main`'s newest commit, and no preflight calls the finish gate

#### Scenario: a loop brings main, whatever green names {#coding-loop/FR-261/S2}
- **GIVEN** a loop of two tasks on `main` while `origin/green` stays a commit behind
- **WHEN** a commit lands on `main` during the first task
- **THEN** the second task's turn sees that commit, and the one base merge recorded names `main`

#### Scenario: a dependency is read on main {#coding-loop/FR-261/S3}
- **GIVEN** open change 12-ledger with a task on `lib/b/ledger.ex`, change c depending on it with a task on the same file, and `origin/green` at the commit before
- **WHEN** c's start point is taken with the dependency open, archived on main and named `12-ledger` or `12`, or named `99-gone`, which names no change
- **THEN** each starts from `main`; only the open dependency holds c's task

## ADDED Requirements

### Requirement: `coding-loop/FR-10471` - a repair task names the repository's files

The log text in the task of a generated `repair-main` change (`coding-loop/FR-2231`) SHALL hold no terminal colour code, SHALL name each file the base head tracks by its repository path and not by the proving checkout's path, SHALL hold only whole lines within 4000 bytes, and SHALL be preceded by one line naming each failing test file once, at most 10.

#### Scenario: the check command runs {#coding-loop/FR-10471/S1}
- **GIVEN** a 2 MB check log that names three failing test files five times each, coloured and under `/home/gate/prepush/resher/`
- **WHEN** the repair change is prepared and its task's first prompt is built
- **THEN** the prompt's check command is `mix test` with those three repository paths, each once and each a file of the tree, and the prompt holds no colour code and no `/home/gate/prepush/resher/`
