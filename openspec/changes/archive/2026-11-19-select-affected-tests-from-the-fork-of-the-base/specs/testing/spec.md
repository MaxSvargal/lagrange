## ADDED Requirements

### Requirement: `testing/FR-1374` - `--since-base` selects by the diff from the base's fork

`mix gatehouse.affected --since-base` SHALL take the base from
`Gatehouse.Base.ref/1` and the fork from `Gatehouse.Base.fork/2`. When there
is a fork, it SHALL select every test file whose closure holds a file
changed between the fork and the working tree, untracked files not ignored
included, with the fork as the base the closure compares a changed file
with, and SHALL print one line `base: <base> (fork <sha>)`, the sha in full,
before the line that counts the selected files. A commit the base gained
after the fork SHALL NOT change the selection. `--dry-run`, `--explain`,
`--part` and `--gate` SHALL act on this selection as they act on the
selection of `--since`.

#### Scenario: the fork, not the tip, starts the diff {#testing/FR-1374/S1}
- **GIVEN** a git checkout on a branch cut from `main`, a branch commit that changes a file only test A reaches, and a later `main` commit that changes a file only test B reaches
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs with base `main`
- **THEN** it prints `base: main (fork <sha>)` with the sha of the branch's fork from `main`, selects A, and does not select B

#### Scenario: a base that moves on keeps the selection {#testing/FR-1374/S2}
- **GIVEN** the checkout of S1 and the selection `--since-base --dry-run` printed
- **WHEN** `main` gains another commit that changes a file every test reaches and the task runs again
- **THEN** the fork line names the same sha and the selection is the same

#### Scenario: the explanation names the branch's change {#testing/FR-1374/S3}
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs on the checkout of S1
- **THEN** the line of A names the file the branch commit changed, and no line names the file only `main` changed

#### Scenario: function reach compares with the fork {#testing/FR-1374/S4}
- **GIVEN** the closure in `node` mode, a file whose function `f` the branch changed and whose function `g` only a later `main` commit changed, a test reaching `f` and another reaching only `g`
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs with base `main`
- **THEN** the first test is selected with the cause naming `f`, and the second is not selected

#### Scenario: the base comes from the base resolution {#testing/FR-1374/S5}
- **GIVEN** `GATEHOUSE_BASE` set to a branch `develop` that the checkout's branch was cut from, and `.gatehouse.exs` naming `main`
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs
- **THEN** the fork line names `develop` and the fork of HEAD from `develop`

### Requirement: `testing/FR-1375` - without a fork the affected run selects every test

When `Gatehouse.Base.fork/2` returns no fork for the base, because the base
ref does not exist in the checkout or HEAD shares no commit with it,
`mix gatehouse.affected --since-base` SHALL print one line
`base: <base>, no fork: <reason>` with the reason `Gatehouse.Base.fork/2`
gives, SHALL select every test file with the cause `no fork`, and SHALL
end as a run of that selection, not with an exception.

#### Scenario: a missing base runs the whole suite {#testing/FR-1375/S1}
- **GIVEN** a git checkout with no ref named `nowhere`
- **WHEN** `mix gatehouse.affected --since-base --dry-run` runs with base `nowhere`
- **THEN** it prints `base: nowhere, no fork: ` and the reason, and selects every test file

#### Scenario: an unrelated history runs the whole suite {#testing/FR-1375/S2}
- **GIVEN** a git checkout whose base branch is an orphan branch that shares no commit with HEAD
- **WHEN** `mix gatehouse.affected --since-base --explain --dry-run` runs
- **THEN** it prints the no-fork line, selects every test file, and each selection line names the cause `no fork`

### Requirement: `testing/FR-1376` - `--since` and `--since-base` together are a usage error

`mix gatehouse.affected` given both `--since REF` and `--since-base` SHALL
stop before it builds a graph or selects a file, with an error that names
both flags and says to pass one, and SHALL run no test.

#### Scenario: both diff flags stop the task {#testing/FR-1376/S1}
- **WHEN** `mix gatehouse.affected --since main --since-base` runs
- **THEN** it raises a Mix error naming `--since` and `--since-base`, and no test runs
