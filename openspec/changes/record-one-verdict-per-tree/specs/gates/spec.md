## ADDED Requirements

### Requirement: `gates/FR-048` - the runner records one verdict per tree, settings and rung

Every `mix gatehouse.run RUNG` SHALL end by appending one row to
`<git-common-dir>/gatehouse/verdicts.jsonl` holding `tree`, `settings`
(the fingerprint of `gates/FR-040`), `gate` (the rung name), `status`, `commit`, `at`,
`seat` and the failed steps. The row SHALL be written by the
runner whether the run passed or failed, and no mix alias step or task other than the runner
SHALL write a rung row. A run whose judged files are not a git tree (a
dirty worktree without `--tree`) SHALL write no row and SHALL print
`no verdict: the worktree is dirty`. For one key of tree, settings and
rung the last row SHALL decide.

#### Scenario: a passing run writes one row {#gates/FR-048/S1}
- **GIVEN** a clean worktree whose HEAD tree is T and a rung `prepush` whose steps pass
- **WHEN** `mix gatehouse.run prepush` exits 0
- **THEN** `verdicts.jsonl` gains exactly one row with `tree` T, `gate` `prepush`, `status` `ok`, the current `settings` fingerprint and the seat name

#### Scenario: a failed run writes a failed row naming the step {#gates/FR-048/S2}
- **GIVEN** the same worktree with a step `format` that fails
- **WHEN** `mix gatehouse.run prepush` exits 1
- **THEN** the new row has `status` `failed` and its `failed` list names the step `format`

#### Scenario: a dirty run records nothing {#gates/FR-048/S3}
- **GIVEN** a worktree with an unstaged edit and no `--tree`
- **WHEN** `mix gatehouse.run prepush` exits 0
- **THEN** `verdicts.jsonl` is unchanged and the output holds `no verdict: the worktree is dirty`

#### Scenario: the last row decides {#gates/FR-048/S4}
- **GIVEN** an `ok` row and then a `failed` row for tree T, the current fingerprint and `prepush`
- **WHEN** `Gatehouse.Verdicts.lookup/3` reads T, the fingerprint and `prepush`
- **THEN** it returns the `failed` row

### Requirement: `gates/FR-049` - a trunk push passes on an `ok` verdict of its tree from any worktree

`mix gatehouse.passed RUNG COMMIT` SHALL exit 0 only when the last row
for the tree of COMMIT, the current settings fingerprint and RUNG has
status `ok`, whichever worktree or seat wrote it. A missing row SHALL exit 1
naming `mix gatehouse.run RUNG`. A row whose fingerprint differs SHALL
not count, and the exit SHALL name each setting whose value differs. The
pre-push hook SHALL read a trunk push only through this task.

#### Scenario: a pass from a sibling worktree counts {#gates/FR-049/S1}
- **GIVEN** two worktrees of one checkout, and an `ok` `prepush` row for tree T written from worktree A
- **WHEN** worktree B, whose HEAD commit has tree T, runs `mix gatehouse.passed prepush HEAD`
- **THEN** it exits 0

#### Scenario: no row names the run {#gates/FR-049/S2}
- **GIVEN** no row for tree T
- **WHEN** `mix gatehouse.passed prepush HEAD` runs
- **THEN** it exits 1 and the output holds `mix gatehouse.run prepush`

#### Scenario: another fingerprint names the differing setting {#gates/FR-049/S3}
- **GIVEN** an `ok` row for tree T written while `heavy.workers` was 2, and the current setting is 4
- **WHEN** `mix gatehouse.passed prepush HEAD` runs
- **THEN** it exits 1 and the output names `heavy.workers` with both values

### Requirement: `gates/FR-050` - verdicts from a seat sync as rows

`mix gatehouse.verdicts.sync [--from SEAT]` SHALL read the verdict store
of SEAT over ssh, using the host and path the seat file of `gates/FR-042`
names, and SHALL append each row whose tree exists in this checkout and
is not yet present, marking it with `synced_from`. A row carrying a
records patch SHALL be appended only after the patch passes the path check of
`coding-loop/FR-389` and is committed alone on the row's commit, the row then naming that records commit; a refused patch SHALL leave the row out and name
it. The hand-back SHALL call this task where it imported a pass before.
An unreachable seat SHALL exit 75 and append nothing.

#### Scenario: a host row arrives for a local tree {#gates/FR-050/S1}
- **GIVEN** a seat store holding an `ok` `prepush` row for tree T, and T exists locally
- **WHEN** `mix gatehouse.verdicts.sync --from loop` runs
- **THEN** the local store gains that row with `synced_from` `loop`, and a second run appends nothing

#### Scenario: a row for an unknown tree is skipped {#gates/FR-050/S2}
- **GIVEN** a seat row for tree U that this checkout does not have
- **WHEN** the sync runs
- **THEN** no row for U is appended and the output counts it as skipped

#### Scenario: a refused records patch keeps the row out {#gates/FR-050/S3}
- **GIVEN** a seat row whose records patch touches a path outside the records the check of `coding-loop/FR-389` allows
- **WHEN** the sync runs
- **THEN** the row is not appended and the output names the row's tree and the refused path

#### Scenario: an unreachable seat is a retry {#gates/FR-050/S4}
- **GIVEN** a seat file naming a host that refuses the connection
- **WHEN** the sync runs
- **THEN** it exits 75 and the local store is unchanged

### Requirement: `gates/FR-051` - the verdict store is the only record of a gate pass

Gatehouse SHALL neither write nor read `_build/*.passed`. The per-step
skip of a step that passed on the same inputs SHALL read the step key
store. `mix gatehouse.passed.record`, `mix gatehouse.passed.import`,
`Gatehouse.PassImport` and `Gatehouse.GateAlias` SHALL not exist.
`mix gatehouse.githooks --check` SHALL report a project alias whose
steps call `gatehouse.passed.record`, naming the alias and the line.

#### Scenario: no ledger file is written {#gates/FR-051/S1}
- **GIVEN** a clean worktree with no `_build/prepush.passed`
- **WHEN** `mix gatehouse.run prepush` passes
- **THEN** no file matching `_build/*.passed` exists afterwards

#### Scenario: an old ledger is not read {#gates/FR-051/S2}
- **GIVEN** a `_build/prepush.passed` line naming HEAD, and no verdict row for HEAD's tree
- **WHEN** `mix gatehouse.passed prepush HEAD` runs
- **THEN** it exits 1

#### Scenario: a step skip comes from the step key store {#gates/FR-051/S3}
- **GIVEN** a step `credo` that passed on inputs I, recorded in the step key store, and no `_build` ledger
- **WHEN** the rung runs again on inputs I
- **THEN** `credo` is reported as passed earlier and is not run

#### Scenario: an old recording alias is a finding {#gates/FR-051/S4}
- **GIVEN** a fixture `mix.exs` whose `prepush` alias ends with `gatehouse.passed.record prepush`
- **WHEN** `mix gatehouse.githooks --check` runs
- **THEN** it exits 1 naming `prepush` and the line

## REMOVED Requirements

### Requirement: `testing/FR-1191` - `mix gatehouse.passed.record GATE` records a gate's pass for HEAD

**Reason**: A pass is recorded by the runner at the end of every rung run
(`gates/FR-048`). An alias step that a product must remember to append is
the failure this change removes.

**Migration**: Drop `gatehouse.passed.record RUNG` from the project's
aliases and run the rung as `mix gatehouse.run RUNG`.
`mix gatehouse.githooks --check` names any alias that still calls it
(`gates/FR-051`).

### Requirement: `testing/FR-1111` - a pass proven in another checkout is imported when its tree is this one's

**Reason**: Every worktree of a checkout reads one store keyed by tree
(`gates/FR-049`), and a seat's rows arrive through
`mix gatehouse.verdicts.sync` (`gates/FR-050`), so no ledger line needs
copying.

**Migration**: Replace `mix gatehouse.passed.import` with
`mix gatehouse.verdicts.sync --from SEAT`. The hand-back calls it itself.
