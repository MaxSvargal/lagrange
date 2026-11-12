## ADDED Requirements

### Requirement: `coding-loop/FR-256` — one command lands branches and pushes the green tree

`mix lagrange.ship BRANCH... [--name NAME] [--log PATH]` SHALL run the
landing of `coding-loop/FR-249` with the same arguments and, only when it
passes, fetch `origin` in the land tree, check that `origin/main` is an
ancestor of the tree's head, push `HEAD:main` with ssh keepalives, and
check with `git ls-remote` that origin's `main` is the tree's head. With
`--log`, it SHALL then append one tab-separated row to PATH naming the
date, the pushed sha, the branches and a command that undoes the push.
The first failing step SHALL stop it with the step and its fix, and
nothing SHALL be pushed unless every step before the push passed.

#### Scenario: a red land pushes nothing {#coding-loop/FR-256/S1}
- **WHEN** `mix precommit` fails in the land tree
- **THEN** the command fails naming `mix precommit`, origin's `main` is unchanged and PATH gains no row

#### Scenario: a green land is pushed and logged {#coding-loop/FR-256/S2}
- **WHEN** `mix lagrange.ship lane/one lane/two --log PATH` runs and every step passes
- **THEN** origin's `main` is the land tree's head, and PATH gains one row with `push main <sha>`, both branches and a command that restores the previous `main`'s content

#### Scenario: main moved after the land {#coding-loop/FR-256/S3}
- **WHEN** origin's `main` gains a commit the land tree lacks after the landing passed
- **THEN** the command fails naming `origin/main moved` and its fix, origin's `main` stays where it moved, and PATH gains no row

### Requirement: `coding-loop/FR-257` — a landed lane is removed in one command

`mix gatehouse.lane.done NAME [--branch BRANCH]` SHALL remove the
worktree `mix gatehouse.lane.new NAME` made and its branch (`lane/NAME`
unless `--branch` names another) only when the branch is an ancestor of
the local `origin/main`. Otherwise it SHALL name the branch's commits
`origin/main` lacks and remove nothing. A worktree with uncommitted files
SHALL be kept.

#### Scenario: a merged lane is removed {#coding-loop/FR-257/S1}
- **WHEN** `lane/one` is an ancestor of `origin/main` and the command runs for `one`
- **THEN** its worktree and branch are gone and other lanes are untouched

#### Scenario: an unmerged lane is refused {#coding-loop/FR-257/S2}
- **WHEN** `lane/two` has a commit `origin/main` lacks and the command runs for `two`
- **THEN** it fails naming that commit, and the worktree and branch remain

### Requirement: `coding-loop/FR-258` — one table shows the lane worktrees

`mix lagrange.lanes` SHALL print one row per worktree under the lanes
root beside the main checkout, with its directory, its branch, its
commits ahead of the local `origin/main`, whether `origin/main` holds it,
the age of its last commit, its count of uncommitted files, and each
OpenSpec change it touches with that change's `status`. It SHALL fetch
nothing and change no ref, index or file.

#### Scenario: the table rows {#coding-loop/FR-258/S1}
- **WHEN** one lane has a committed draft change, an uncommitted approved change and an untracked file, a second lane equals `main`, and a third worktree lies outside the lanes root
- **THEN** the first row shows 1 ahead, not merged, 2 uncommitted files and both changes with their status, the second shows 0 ahead and merged with no change, and the third worktree has no row
