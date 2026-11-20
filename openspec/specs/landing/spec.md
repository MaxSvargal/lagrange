# landing Specification

## Purpose
Landing lanes: merging, gating and pushing branches, the base a landing lands on, and the rehearsal and preflight in front of it.

## Requirements

### Requirement: `coding-loop/FR-238` - status shows a red main when the mirror records one

`mix lagrange.loop status` SHALL, when the repository's `origin` is an existing local directory holding `lagrange-green-failed`, show a line `Red main: <sha> <log path or reason>` from that file before the runs, and `status --json` SHALL carry the same text as `red_main`. It SHALL show nothing when there is no such file or `origin` is not a local directory.

#### Scenario: a marker in the mirror shows the sha and the log path {#coding-loop/FR-238/S1}
- **GIVEN** a checkout whose `origin` is a directory holding `lagrange-green-failed` with a sha and a log path
- **WHEN** `status` is reported
- **THEN** the report and the JSON carry the sha and the log path on a `Red main:` line

#### Scenario: no marker shows nothing {#coding-loop/FR-238/S2}
- **GIVEN** a checkout whose `origin` is a directory without the file, and another with no origin
- **WHEN** `status` is reported
- **THEN** neither report has a `Red main:` line

### Requirement: `coding-loop/FR-266` - landing rehearses every change whose rehearsal is missing or stale

`mix lagrange.land` SHALL rehearse, before its gates, each open change whose
`rehearsal.txt` is missing or records another tree of
`packages/lagrange_loop/lib` than the landing tree, the set the
`loop.rehearsal` step of `prepush` fails on, and commit each file written.

#### Scenario: a change with no rehearsal is rehearsed {#coding-loop/FR-266/S1}
- **GIVEN** an open change with no `rehearsal.txt`, and one whose file records another tree
- **WHEN** `mix lagrange.land` reaches its rehearsal step
- **THEN** both are rehearsed and a `rehearsal.txt` of each is committed before the gates run

### Requirement: `coding-loop/FR-255` — landing fetches deps after a merge that changed a lock

After each merge into the landing tree, `mix lagrange.land` SHALL run
`mix deps.get` in the directory of every `mix.lock` that merge changed,
before the next gate, and SHALL run it for no merge that left every
`mix.lock` unchanged. A `mix deps.get` that fails SHALL stop the command
with its output, the directory and the fix, before any gate runs.

#### Scenario: a branch changed the lock {#coding-loop/FR-255/S1}
- **WHEN** a landed branch changes `mix.lock`
- **THEN** `mix deps.get` runs in the land tree before the first gate

#### Scenario: main changed the lock before the run {#coding-loop/FR-255/S2}
- **WHEN** `origin/main` changed `mix.lock` before `mix lagrange.land` runs
- **THEN** `mix deps.get` runs before the first gate

#### Scenario: main changed the lock during the gates {#coding-loop/FR-255/S3}
- **WHEN** `origin/main` changes `mix.lock` while the gates run
- **THEN** `mix deps.get` runs after the first round and before the second round's gates

#### Scenario: no lock changed {#coding-loop/FR-255/S4}
- **WHEN** a moved `origin/main` leaves every `mix.lock` unchanged
- **THEN** `mix deps.get` does not run

#### Scenario: deps.get fails {#coding-loop/FR-255/S5}
- **WHEN** `mix deps.get` exits non-zero
- **THEN** the command fails naming `mix deps.get`, the directory and the fix, and no gate runs

### Requirement: `coding-loop/FR-274` - a base red past a threshold opens an item

On the first tick that finds the red marker of `coding-loop/FR-238`
after a green one, the watch SHALL record a `base_red` event with the
marker's sha and reason. On the first tick that finds no marker after a
`base_red`, it SHALL record a `base_green` event. While the base has
been red for `loop: [health: [red_minutes:]]` or longer (default 120),
counted from that `base_red`, the watch SHALL keep one open item
addressed to the orchestrator. The item SHALL name the sha, the time the
base turned red, the marker's reason, and how many commits `green` is
behind the base when `green` exists. The watch SHALL run `on_wait` once
when it opens the item, and SHALL close the item on `base_green`. With
`red_minutes: nil` it SHALL open no item; the events stay.

#### Scenario: red under the threshold opens nothing {#coding-loop/FR-274/S1}
- **GIVEN** a mirror marker `abc123\tlog /srv/x.log` first seen 60 minutes ago, and `red_minutes: 120`
- **WHEN** the watch ticks
- **THEN** one `base_red` event exists and no red base item is open

#### Scenario: red past the threshold opens one item {#coding-loop/FR-274/S2}
- **GIVEN** the same marker first seen 121 minutes ago
- **WHEN** the watch ticks twice
- **THEN** one item names `abc123`, the time the base turned red and `/srv/x.log`, and `on_wait` ran once

#### Scenario: green closes it {#coding-loop/FR-274/S3}
- **GIVEN** an open red base item
- **WHEN** the marker is removed and the watch ticks
- **THEN** a `base_green` event is recorded and the item is closed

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

### Requirement: `coding-loop/FR-288` - the finish rehearses once per tree

The finish SHALL NOT run a rehearsal turn when the change's
`rehearsal.txt` records outcome `converged` for the current
`packages/lagrange_loop/lib` tree.

#### Scenario: a rehearsal already recorded {#coding-loop/FR-288/S1}
- **GIVEN** a change whose `rehearsal.txt` records the current lib tree and the finish gate asks for a rehearsal
- **WHEN** the finish grades the change
- **THEN** no rehearsal turn runs

### Requirement: `coding-loop/FR-290` - a loop diffs against the commit its worktree was cut from

The runner SHALL grade, hand off and review a branch against the fork
point of the branch and the start point the worktree was cut from, and
SHALL NOT diff against the base branch's name, which a host's checkout
may hold at an older commit.

#### Scenario: a local base older than the start point {#coding-loop/FR-290/S1}
- **GIVEN** a repository whose local `main` lags `origin/green` by a commit that adds `lib/other.ex`, and the plan worktree cut from `origin/green`
- **WHEN** the plan run checks its plan of change C
- **THEN** no finding names `lib/other.ex` and the plan converges

### Requirement: `coding-loop/FR-268` - a local base follows its upstream

When the loop fetches its base and the base is a local branch with an
upstream, the loop SHALL fetch the upstream's remote and SHALL move the
branch to the upstream's commit only by a fast-forward: by a fast-forward
merge when the checkout is on that branch and its tracked tree is clean,
and by a fast-forward of the ref when no checkout is on that branch. The
loop SHALL NOT reset the branch or merge a commit that is not a
fast-forward. When the branch and its upstream have diverged, the loop
SHALL leave the branch where it is and print one line naming the branch's
commit and the upstream's commit. A base written `remote/branch` SHALL
keep being fetched from that remote.

#### Scenario: a base behind its upstream is fast-forwarded {#coding-loop/FR-268/S1}
- **GIVEN** a loop checkout on a clean `main` whose upstream gained a commit on the remote
- **WHEN** the loop fetches its base `main`
- **THEN** `main` and the working tree are at the remote's commit

#### Scenario: a base equal to its upstream is left alone {#coding-loop/FR-268/S2}
- **GIVEN** a loop checkout on `main` at its upstream's commit
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and nothing is printed

#### Scenario: a diverged base is kept and named {#coding-loop/FR-268/S3}
- **GIVEN** a `main` with a local commit its upstream lacks, and an upstream with a commit `main` lacks
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its local commit, and one printed line names both commits

#### Scenario: a dirty checkout is not merged {#coding-loop/FR-268/S4}
- **GIVEN** a loop checkout on `main` behind its upstream with a tracked file changed
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and the changed file keeps its content

#### Scenario: a base not checked out is fast-forwarded as a ref {#coding-loop/FR-268/S5}
- **GIVEN** a checkout with `HEAD` detached and a `main` behind its upstream
- **WHEN** the loop fetches its base `main`
- **THEN** `main` names the upstream's commit and `HEAD` is where it was

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

The `loop.rehearsal` step SHALL take its scope only from its arguments,
`--scope all` or `--scope touched` (the default), and the prepush and landing
step lists SHALL pass `--scope all`. The step run alone with the same
arguments on the same tree SHALL judge the same changes and reach the same
verdict as inside the gate, whatever the environment holds.

#### Scenario: alone and inside prepush {#coding-loop/FR-360/S1}
- **GIVEN** a tree where 37 open changes hold a rehearsal of an older loop tree and the diff changes `runner.ex`
- **WHEN** `mix gatehouse.step loop.rehearsal --scope all` runs alone, and then `mix prepush` runs
- **THEN** both refuse the same 37 changes

#### Scenario: the environment does not switch scope {#coding-loop/FR-360/S2}
- **GIVEN** `LAGRANGE_PREPUSH=1` in the environment and no `--scope` argument
- **WHEN** the step runs
- **THEN** it judges the touched changes only, and its line says scope `touched`

### Requirement: `coding-loop/FR-252` - the finish rehearses a loop change itself

When the finish gate of a converged change, or the gate of its
landing, fails with `loop.rehearsal` (`coding-loop/FR-246`) naming only
that change as its one failing step, the finish SHALL rehearse the
change on its worktree as `mix lagrange.loop rehearse` does, SHALL
commit the `rehearsal.txt` it writes on the change's loop branch, and
SHALL run the gate again. A rehearsal that does not converge SHALL
replace the step's finding with one that carries the rehearsal's
outcome. A repair task SHALL NOT carry a `loop.rehearsal` finding for
the change it repairs.

#### Scenario: a converged rehearsal is committed and the change lands {#coding-loop/FR-252/S1}
- **GIVEN** a change whose task edits `packages/lagrange_loop/lib/` and a finish gate that fails `loop.rehearsal` for it until its `rehearsal.txt` exists
- **WHEN** the loop finishes the change and the rehearsal's turn converges
- **THEN** a commit `CHANGE: rehearsal` holding `rehearsal.txt` lands with the change, the reviewer runs, and no repair task opens

#### Scenario: a rehearsal that does not converge goes to a repair with its outcome {#coding-loop/FR-252/S2}
- **GIVEN** the change of S1 whose landing's gate fails `loop.rehearsal` for it
- **WHEN** the finish rehearses it and the rehearsal's turn ends blocked
- **THEN** repair task `finish-1` opens, its prompt holds the rehearsal's outcome and not the `loop.rehearsal` finding, and nothing lands

### Requirement: `coding-loop/FR-386` - the preflight extract resolves links that point inside the repository

The extract of `coding-loop/FR-315` SHALL hold, from the same commit, the
target of every symbolic link under `openspec/` that points inside the
repository, so that a change validates in the extract as it does in a full
checkout. A link whose target lies outside the repository SHALL NOT be
followed. A refusal from `openspec validate --strict` SHALL carry its first
finding on its first line, after "fails openspec validate --strict:".

#### Scenario: a schema behind a link validates {#coding-loop/FR-386/S1}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a schema directory elsewhere in the repository, and a change that uses a schema from it
- **WHEN** the preflight runs for the change with the real `openspec` validation
- **THEN** it returns no reason

#### Scenario: a link outside the repository is not followed {#coding-loop/FR-386/S2}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a path outside the repository
- **WHEN** the preflight builds its extract
- **THEN** nothing outside the repository is copied into the extract

#### Scenario: the first finding is on the first line {#coding-loop/FR-386/S3}
- **GIVEN** a change that fails validation with a finding
- **WHEN** the preflight refuses it
- **THEN** the reason's first line holds "fails openspec validate --strict:" followed by the first finding

### Requirement: `coding-loop/FR-315` - the preflight validates the change at the commit the run starts from

The preflight of `coding-loop/FR-021` SHALL validate each change with
`openspec validate CHANGE --strict` over the `openspec/` tree of the
commit the run starts from (the start point of `Runner.run/3`, the base
or `origin/green`), extracted into a temporary directory that is removed
afterwards, and SHALL NOT read the working tree of the loop's checkout
for it. A checkout detached on an older or a newer commit, or with
uncommitted edits under `openspec/`, SHALL neither refuse a change that
validates at the start commit nor admit one that does not. A start
commit that cannot be read SHALL be the one reason "the base ref ... is
missing" that the preflight already gives, not a validation failure.

#### Scenario: a lagging checkout does not refuse a change {#coding-loop/FR-315/S1}
- **GIVEN** a fixture repository whose base holds a valid change C, and the loop's checkout detached on an older commit that has no `openspec/changes/C/`
- **WHEN** the preflight runs for C with the base as its start commit and the real `openspec` validation
- **THEN** it returns no reason, and the checkout's HEAD and working tree are as before

#### Scenario: a checkout does not admit a change the base breaks {#coding-loop/FR-315/S2}
- **GIVEN** a base commit whose change C fails `openspec validate --strict`, and the loop's checkout holding an older, valid copy of C in its working tree
- **WHEN** the preflight runs for C with the base as its start commit
- **THEN** it returns one reason "C fails openspec validate --strict", and no temporary directory of the run is left

### Requirement: `coding-loop/FR-318` - a diverged local base is one inbox item

When the loop's local base branch and its upstream have diverged
(`coding-loop/FR-268`), the watch SHALL keep one open inbox item for the
orchestrator per base branch, keyed `diverged:<branch>`, naming the
branch's and the upstream's commits, the count of commits only on each
side and the subjects of up to five local-only commits, and updated in
place while the divergence lasts. It SHALL close the item on the first
tick that finds the branch equal to, behind or ahead only of its
upstream. `mix lagrange.loop status` SHALL print the same facts on one
line while the item is open. The watch SHALL go on reading the local
branch, as `coding-loop/FR-268` says.

#### Scenario: divergence opens one item {#coding-loop/FR-318/S1}
- **GIVEN** a loop checkout whose `main` holds two commits its upstream lacks and whose upstream gained one commit
- **WHEN** the watch ticks twice
- **THEN** one open item keyed `diverged:main` names both commits, `2` local and `1` upstream and the two local subjects, no second item exists, and `status` prints a line holding `diverged`

#### Scenario: the item closes when the divergence ends {#coding-loop/FR-318/S2}
- **GIVEN** the open item of `coding-loop/FR-318/S1`
- **WHEN** the local commits are reset away by a person so `main` is behind its upstream, and the watch ticks
- **THEN** `main` is fast-forwarded by `coding-loop/FR-268`, the item is closed, and `status` prints no `diverged` line
