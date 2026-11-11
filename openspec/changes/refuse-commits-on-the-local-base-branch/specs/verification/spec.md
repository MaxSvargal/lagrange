## MODIFIED Requirements

### Requirement: `verification/FR-1003` — an agent does not edit read-only paths

The `:readonly` step SHALL refuse, for an agent actor, a diff that adds,
changes or deletes a file matching a `readonly:` glob, and SHALL report it for
any other actor. `mix gatehouse.install` SHALL put `.gatehouse.exs` in
`readonly:`.

`GATEHOUSE_ACTOR` SHALL name the actor for every check that asks who is
committing: `agent` for an agent session's diff, `runner` for the loop's
own commits, and unset, or any other value, for a person. Other drafts
read these values from here.

The base ref this step and `verification/FR-1002` and `FR-1004` compare
against SHALL be `mix gatehouse.run --base REF` when given, else the
`base:` setting, else `main`. When the base ref has an upstream (`REF@{upstream}`), the diff SHALL start from the nearer of where HEAD left the ref and where HEAD left the upstream, the one that descends from the other, so commits on either that HEAD already holds are not the work's, whether the local ref is behind its upstream or diverged from it. When HEAD holds both and neither descends from the other, the diff SHALL start from a merge of the two, so the commits of both are not the work's; a merge that conflicts SHALL leave the diff starting where HEAD left the ref. During a merge, HEAD SHALL count `MERGE_HEAD` as its parent, so the merged base's commits are not the work's before the merge commit either. When the current branch is the base branch,
or HEAD is detached at the base commit, the read-only, task-ledger and
test-integrity steps SHALL end `skipped` and say why. A named branch at
the base commit SHALL be checked. The pre-commit hook SHALL refuse a commit whose current branch is the base branch, except a merge commit made by `mix lagrange.land` and a commit by the person actor, and SHALL name a lane or intake branch as the place for the commit.

#### Scenario: the gate config {#verification/FR-1003/S1}
- **WHEN** an agent's diff changes `.gatehouse.exs`
- **THEN** the step blocks and names the path and the glob it matched

#### Scenario: no setting {#verification/FR-1003/S2}
- **WHEN** `readonly:` is absent and the install has not run
- **THEN** the step finds nothing

#### Scenario: a configured base branch {#verification/FR-1003/S3}
- **GIVEN** `base: "develop"`, and a branch cut from `develop` that is behind `main`
- **WHEN** an agent's diff on that branch changes a `readonly:` file that `develop` and `main` hold differently
- **THEN** the step compares against `develop`, blocks, and names `develop` as the base

#### Scenario: the base branch itself {#verification/FR-1003/S5}
- **GIVEN** `base: "develop"` and the current branch `develop`
- **WHEN** an agent stages a change to a `readonly:` file and the gate runs
- **THEN** the read-only, task-ledger and test-integrity steps end `skipped`, each saying the branch is the base

#### Scenario: a base behind its upstream {#verification/FR-1003/S6}
- **GIVEN** a local `main` behind its upstream, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits the upstream gained after `main`

#### Scenario: a base diverged from its upstream {#verification/FR-1003/S7}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch cut from the upstream
- **WHEN** the branch adds one file and a diff check runs against `main`, or against `origin/main` with `--base`
- **THEN** the check sees only that file

#### Scenario: a branch that merged both sides of a diverged base {#verification/FR-1003/S8}
- **GIVEN** a local `main` with a commit its upstream lacks, an upstream with a commit `main` lacks, and a branch that merged both
- **WHEN** the branch adds one file and a diff check runs against `main`
- **THEN** the check sees only that file, not the commits of either side

#### Scenario: a commit on the local base branch is refused {#verification/FR-1003/S9}
- **GIVEN** a checkout on `main`, the base branch, and a staged draft change or an approval
- **WHEN** an agent or orchestrator actor commits
- **THEN** the pre-commit hook refuses, names `main` as the base branch and names a lane or intake branch as the place for the commit

#### Scenario: a land merge and a person's commit pass {#verification/FR-1003/S10}
- **GIVEN** a checkout on `main`
- **WHEN** `mix lagrange.land` makes its merge commit, or the person actor commits
- **THEN** the hook lets both through

## ADDED Requirements

### Requirement: `verification/FR-1186` - a lane is cut from the base's upstream

`mix gatehouse.lane.new NAME` without `--base` SHALL cut the lane from the
upstream of the configured base branch (`BASE@{upstream}`) when it has one,
and from the local base branch only when it has none. The local base branch
SHALL NOT be the default start of a lane while its upstream exists.

#### Scenario: a local main behind its upstream {#verification/FR-1186/S1}
- **GIVEN** a local `main` 53 commits behind `origin/main`
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane's branch starts at `origin/main`

#### Scenario: a base with no upstream {#verification/FR-1186/S2}
- **GIVEN** a repository whose base branch has no upstream
- **WHEN** `mix gatehouse.lane.new one` runs with no `--base`
- **THEN** the lane starts at the local base branch
