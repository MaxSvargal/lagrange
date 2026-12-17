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

### Requirement: `coding-loop/FR-1573` - a superseding entry carries the approvals of the entries it supersedes

When `enqueue` supersedes an entry (`coding-loop/FR-953`), the new entry's `approve` names SHALL be its own names followed by the names of each superseded entry not yet in the list, in first-seen order, less every name whose change the base's `main` already carries as approved. The supersede record SHALL name the carried names. With `--no-carry` the entry SHALL keep only its own names and the record SHALL name the names dropped.

#### Scenario: the names move to the new entry {#coding-loop/FR-1573/S1}
- **GIVEN** a queued entry for `lane/a` with approve `x y z` and a branch `lane/a2` descending from it, queued with approve `w`
- **WHEN** `lane/a2` is queued
- **THEN** its entry holds approve `w x y z` and the supersede record names `x y z` as carried

#### Scenario: an approved change is not carried {#coding-loop/FR-1573/S2}
- **GIVEN** the superseded entry names `x y` and `main` already carries `y` as approved
- **WHEN** the superseding entry is queued
- **THEN** its approve holds `x` only

#### Scenario: no carry is explicit {#coding-loop/FR-1573/S3}
- **GIVEN** the superseded entry names `x y`
- **WHEN** the new entry is queued with `--no-carry`
- **THEN** its approve is empty and the supersede record names `x y` as dropped

### Requirement: `landing/FR-004` - the hotfix route reads a product's own gates module

`mix gatehouse.hotfix.land` SHALL put the project's own compile path on the
code path before its rehearse step reads the gate steps, so a product whose
`.gatehouse.exs` names its own `gates:` module (built by the compile step in a
child process) gets that module's `loop.rehearsal` verdict instead of an
`UndefinedFunctionError`.

#### Scenario: a product with its own gates module {#landing/FR-004/S1}
- **GIVEN** a product whose `.gatehouse.exs` says `gates: ProductGates`, whose compile step left `ProductGates` on its compile path only, and whose `loop.rehearsal` step rejects the tree
- **WHEN** `mix gatehouse.hotfix.land --skip-tests --dry-run` runs on a hotfix branch
- **THEN** the rehearse step runs `mix lagrange.loop rehearse --stale` and the landing goes on to the fast-forward check

### Requirement: `landing/FR-005` - a landing takes the union of append-only conflicts

`mix lagrange.ship` and `mix gatehouse.hotfix.land` SHALL resolve a merge
conflict whose every hunk only appends lines after the base's lines on each
side, the base's last line perhaps gaining a trailing comma: the result SHALL
be the base, then main's (for the hotfix route, the hotfix's) added lines, then
the other side's, the earlier side's last added line gaining the comma when the
base's last line gained one, committed as the merge. Any other conflict, a file
added on both sides or a file either side removed SHALL still refuse the
landing, naming each file left conflicted.

#### Scenario: two items appended after one list item {#landing/FR-005/S1}
- **GIVEN** `config/config.exs` with `ash_domains: [Resher.Accounts, Resher.Catalog]`, one item per line, and two branches that each append one domain after `Resher.Catalog`, adding its comma
- **WHEN** the second branch lands after the first
- **THEN** the file lists `Resher.Catalog,`, the first branch's domain with a comma and the second's, and the landing goes on

#### Scenario: a conflict that changes a line {#landing/FR-005/S2}
- **GIVEN** one branch renames `Resher.Catalog` and the other appends a domain after it
- **WHEN** the second lands
- **THEN** the landing refuses naming `config/config.exs`, and the merge is aborted

### Requirement: `landing/FR-006` - a landing takes the union of gettext entries

The same landings SHALL resolve a conflict in a `.po` or `.pot` catalog by the
`po` merge by entry (`coding-loop/FR-2690`) when it leaves no entry marked, and
refuse naming the file otherwise.

#### Scenario: entries both sides added {#landing/FR-006/S1}
- **GIVEN** `priv/gettext/default.pot` and two branches that each add a different `msgid` at its end
- **WHEN** the second lands
- **THEN** the catalog holds both entries and the landing goes on

### Requirement: `landing/FR-007` - a landed lane gives back its disk

After a lane or loop run's branch is fully on the base (its head an ancestor of
`origin/main`), the platform SHALL remove its worktree and the per-user build
copies under it (`_build/as-*`), and SHALL leave every worktree whose branch
holds a commit the base lacks, or that holds uncommitted work.

#### Scenario: a landed and an unlanded worktree {#landing/FR-007/S1}
- **GIVEN** two lane worktrees, each with a `_build/as-USER` copy whose files only the account USER may delete, one whose head the base holds and one with a commit the base lacks
- **WHEN** the prune runs on both
- **THEN** the landed one and its build copy are gone, removed as USER through `lagrange-as`, and the other is untouched
