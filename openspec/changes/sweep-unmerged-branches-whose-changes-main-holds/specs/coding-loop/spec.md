## ADDED Requirements

### Requirement: `coding-loop/FR-828` - the branch sweep lists each unmerged branch with the state of its changes on main

`mix gatehouse.branches.sweep` SHALL print one row for each branch of the remote that is not merged into the base branch, except `main`, `green` and refs under `archive/` and `backup/`. A row SHALL give the branch, its tip age and, for each change directory the branch adds or modifies under `openspec/changes/` (the `archive/` directory excluded), the state of that change on the base branch: `archived` when the base's archive index or an archive directory holds it, else the `status:` of its `.openspec.yaml` on the base, else `absent`. A branch SHALL be marked `settled` when it has at least one change, every change is `archived` or `approved` on the base, and every path it changes against the merge base lies under `openspec/`. Without `--archive` the command SHALL change no ref and no file, and SHALL exit 0.

#### Scenario: a branch whose changes main holds is settled {#coding-loop/FR-828/S1}
- **GIVEN** a branch that adds only `openspec/changes/a` and `openspec/changes/b`, where the base holds `a` as `approved` and `b` in `archive/`
- **WHEN** `mix gatehouse.branches.sweep` runs
- **THEN** its row names `a approved` and `b archived` and is marked `settled`

#### Scenario: a branch with a change main lacks or holds as draft stays {#coding-loop/FR-828/S2}
- **GIVEN** a branch that adds `openspec/changes/c`, which the base lacks, and a second whose change the base holds as `draft`
- **WHEN** the sweep runs
- **THEN** the first row names `c absent`, the second names the change `draft`, and neither is marked `settled`

#### Scenario: a branch with a code path stays {#coding-loop/FR-828/S3}
- **GIVEN** a branch that adds an approved change of the base and edits `packages/a/lib/a.ex`
- **WHEN** the sweep runs
- **THEN** its row is not marked `settled` and names the path

#### Scenario: the report writes nothing {#coding-loop/FR-828/S4}
- **WHEN** the sweep runs without `--archive` over a remote with a settled branch
- **THEN** every ref of the remote and of the clone is as before, and the exit status is 0

### Requirement: `coding-loop/FR-829` - the sweep renames a settled branch to archive/ and never deletes a commit

`mix gatehouse.branches.sweep --archive` SHALL, for each settled branch at tip `T`, push `T` to `refs/heads/archive/BRANCH` without force, read the ref back and compare it with `T`, and only then remove `refs/heads/BRANCH` with a lease on `T`. It SHALL leave in place, naming the reason, a branch whose tip is younger than the minimum age (default 24 hours), a branch holding a change with a live claim ref, a branch whose archive name holds another tip, and a branch that moved after the listing. It SHALL print each move as `BRANCH -> archive/BRANCH at SHORT_TIP` and a final count of moved and kept branches, and it SHALL NOT use a forced push or a branch deletion without the lease. Every commit of a moved branch SHALL stay reachable from its `archive/` ref.

#### Scenario: a settled branch is renamed with its tip {#coding-loop/FR-829/S1}
- **GIVEN** a settled branch older than a day on a bare remote
- **WHEN** `mix gatehouse.branches.sweep --archive` runs
- **THEN** `refs/heads/archive/BRANCH` holds the old tip, `refs/heads/BRANCH` is gone, the output names the move, and `git merge-base --is-ancestor TIP archive/BRANCH` exits 0

#### Scenario: a young branch and a taken name stay {#coding-loop/FR-829/S2}
- **GIVEN** a settled branch whose tip is two hours old, and a settled branch whose `archive/` name already holds a different tip
- **WHEN** the sweep runs with `--archive`
- **THEN** both branches are unchanged and each is named with its reason

#### Scenario: a branch that moved after the listing stays {#coding-loop/FR-829/S3}
- **GIVEN** a settled branch that receives a new commit between the listing and the removal
- **WHEN** the removal runs with its lease on the listed tip
- **THEN** the old name stays at the new tip, the archive ref holds the listed tip, and the output names the branch as moved

#### Scenario: a rerun finishes a half move {#coding-loop/FR-829/S4}
- **GIVEN** a remote where `archive/BRANCH` and `BRANCH` hold the same tip, as after an interrupted run
- **WHEN** the sweep runs with `--archive` again
- **THEN** `BRANCH` is removed and `archive/BRANCH` is unchanged
