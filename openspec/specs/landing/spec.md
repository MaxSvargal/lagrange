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

`mix lagrange.ship BRANCH... [--log PATH]` SHALL fetch `origin`, refuse a BRANCH that does not resolve before it
ships any, and then ship each BRANCH in the order given: in a throwaway detached tree on the fetched `origin/main`
it SHALL merge the BRANCH alone with the repository's merge drivers, rewrite its generated files as
`coding-loop/FR-2691` says, fetch deps after a merge that changed a `mix.lock`, and run `mix compile`, each step
with `GATEHOUSE_ACTOR=orchestrator`; after compile the guards of `landing/FR-012` SHALL judge the range, and no other
precommit step, affected test or prepush SHALL run before the push. A green head SHALL be
pushed to `main` alone with ssh keepalives, leased on the main it was built on, and checked with `git ls-remote`;
with `--log`, one tab-separated row SHALL then be appended to PATH naming the date, the pushed sha, the BRANCH and a
command that undoes the push. When the lease fails because `main` moved, the BRANCH SHALL be built once more on
the new main. A BRANCH still conflicted after the drivers SHALL be listed, with its paths, for one agent together
with the one command that ships those branches again; a BRANCH that does not merge or compile SHALL be named with its failing step; a BRANCH whose
step ended with no verdict (`landing/FR-014`) SHALL be named with the command that ships it again and never as red;
none of them stops the next BRANCH. After the last BRANCH, when one landed, the whole prepush of the last pushed head SHALL be
queued on the heavy-run queue and SHALL NOT be waited on; its red SHALL produce fix-forward work or the eject of
the culprit by its failing tests (`coding-loop/FR-1586`), never a hold of the next landing. The command SHALL start no agent turn, SHALL leave the
caller's checkout unchanged and SHALL exit non-zero when a BRANCH did not land.

#### Scenario: a red land pushes nothing {#coding-loop/FR-256/S1}
- **WHEN** `mix lagrange.ship lane/red lane/one --log PATH` runs and `mix compile` fails on `lane/red`
- **THEN** `lane/red` is named with `mix compile`, origin's `main` is `lane/one` landed without `lane/red`, and PATH gains one row, for `lane/one`

#### Scenario: a green land is pushed and logged {#coding-loop/FR-256/S2}
- **WHEN** `mix lagrange.ship lane/one lane/two --log PATH` runs and every step passes
- **THEN** `main` moved twice, first to `lane/one`'s head and then to a head whose first parent is it, `mix compile` ran once for each, no affected test, precommit or prepush ran before a push, `green` is unchanged, and PATH gains one row per branch with `push main <sha>` and a command that restores the previous `main`'s content

#### Scenario: main moved after the land {#coding-loop/FR-256/S3}
- **WHEN** origin's `main` gains a commit while a branch compiles
- **THEN** the lease fails, the branch is built once more on the new main and pushed, and origin's `main` holds both

#### Scenario: a conflict after the drivers {#coding-loop/FR-256/S4}
- **WHEN** `lane/clash` conflicts in `one.txt` with `lane/one`, shipped before it, and `lane/two` follows
- **THEN** `lane/one` and `lane/two` land, the output lists `lane/clash: one.txt` for one agent with `mix lagrange.ship lane/clash`, and the caller's checkout is clean

#### Scenario: the full suite runs after, not before {#coding-loop/FR-256/S5}
- **WHEN** two branches landed
- **THEN** one prepush of the last head is queued with `--branch main --sha HEAD --repo ROOT` and its id printed, nothing waits on it, and a run in which nothing landed queues none

#### Scenario: a step with no verdict is no red {#coding-loop/FR-256/S6}
- **WHEN** `mix compile` exits 75 on `lane/one`
- **THEN** the output says `no verdict: lane/one` with `mix lagrange.ship lane/one`, names no red, the command exits non-zero and origin's `main` did not move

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

### Requirement: `coding-loop/FR-10391` - every writer of main runs one landing check

Every code path that moves `main` SHALL run `Gatehouse.Landing.checks/2` on the tree it lands before the move: the runner's lander, the land queue's lander before its finish gate, and `mix gatehouse.hotfix.land`. The check SHALL run the static steps of `Gatehouse.StaticCheck` under `MIX_ENV=test` with the caller's `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `MIX_EXS` unset. The train SHALL push `main` only; `green` moves by the host's check. A writer that does not call the check SHALL be a named exception with its reason in the scan test.

#### Scenario: the writers of main and green are known {#coding-loop/FR-10391/S1}
- **GIVEN** the library code and host scripts of the repository
- **WHEN** a file writes `main` or `green` on a remote or the base
- **THEN** it calls the landing check or is a named exception, and no exception is stale

### Requirement: `coding-loop/FR-10392` - a red the base has refuses no landing

A landing check finding SHALL refuse the landing only when the base tip lacks it, two findings being the same when their step, file and text without numbers match; the base's findings SHALL be read once per base commit in a kept detached checkout and cached under the common git directory. Without the base's findings, a finding in a file the change did not write SHALL be the base's. `mix lagrange.upgrade` SHALL judge its precommit red by the same rule.

#### Scenario: a red outside the diff lands {#coding-loop/FR-10392/S1}
- **GIVEN** a base whose `lib/old.ex` holds a static red and a branch that adds a green `lib/a.ex`
- **WHEN** the runner's lander or the land queue lands it, with `MIX_BUILD_ROOT` set in its own env
- **THEN** it lands, and the check ran with `MIX_BUILD_ROOT` unset and `MIX_ENV=test`

#### Scenario: the rule {#coding-loop/FR-10392/S2}
- **GIVEN** a base finding in `lib/a.ex` at line 12 and the same finding at line 14
- **WHEN** the rule judges it, with a new finding in `lib/b.ex`
- **THEN** only the `lib/b.ex` finding refuses

#### Scenario: a red inside the diff refuses {#coding-loop/FR-10392/S3}
- **GIVEN** a branch that adds a static red in `lib/a.ex`
- **WHEN** the runner's lander lands it
- **THEN** it refuses with the finding's file and line, and the base stays

### Requirement: `coding-loop/FR-10393` - the local base never moves back over an unpushed merge

With a pushing landing, `follow` SHALL move the local base only forward onto `origin`'s. A local base ahead of `origin` SHALL stay, and the next landing SHALL push its merges with its own, leased on `origin`'s value. A local base that holds merges `origin` lacks while `origin` moved on SHALL stay, and one `unpushed:SHA` item SHALL name both commits.

#### Scenario: an unpushed merge survives follow {#coding-loop/FR-10393/S1}
- **GIVEN** a local `main` one landing ahead of `origin`
- **WHEN** `follow` runs and the next change lands with `push: :main`
- **THEN** the local `main` stays, and `origin`'s `main` becomes the new merge, which holds the earlier one

### Requirement: `coding-loop/FR-10394` - a failed queue entry blocks nobody and leaves with a record

The land queue's lander SHALL skip an entry whose newest outcome at its head is `failed` and land the entries behind it; the entry SHALL be landed again only when its head changes. When the train takes a failed entry that no waiting hand-off names out of the queue, it SHALL log a `superseded` outcome with reason `returned` and open one `train:BRANCH:HEAD` item, and SHALL keep a lane that holds uncommitted files, naming it in the item.

#### Scenario: the entry behind a failed one lands {#coding-loop/FR-10394/S1}
- **GIVEN** two queued entries, the first with a static red in its diff
- **WHEN** the lander runs twice
- **THEN** the first fails at `static` naming only its own file, the second lands, and the second run lands nothing again

#### Scenario: a dequeued failed entry leaves a record {#coding-loop/FR-10394/S2}
- **GIVEN** a failed entry whose lane holds an uncommitted file, and a newer hand-off of its change
- **WHEN** the train settles the hand-offs
- **THEN** the queue is empty, a `superseded`/`returned` outcome and a `train:` item name its head, and the lane and its file stay

### Requirement: `coding-loop/FR-10395` - one lander at a time, and no landing twice

Of lander processes that find the same stale lock, exactly one SHALL take it: a taker SHALL remove a stale lock only while holding the takeover guard `lander.json.takeover` and only while the lock is still the text it judged stale. An entry whose branch ref, as its lane rebased it, is already in the base SHALL leave the queue as `superseded` with reason `merged`, so a landing re-queued by a crash between the swap and the outcome log adds no merge.

#### Scenario: one taker of a stale lock {#coding-loop/FR-10395/S1}
- **GIVEN** a lock whose process is gone
- **WHEN** twelve OS processes take it at one instant
- **THEN** exactly one holds it

#### Scenario: a crash between swap and log {#coding-loop/FR-10395/S2}
- **GIVEN** an entry that was rebased and landed, and is queued again at its pre-rebase head
- **WHEN** the lander runs
- **THEN** the entry leaves as `superseded`/`merged` and `main` is unchanged

### Requirement: `coding-loop/FR-10396` - a static red names its files in reds.jsonl

A gate's red SHALL be recorded in `.gatehouse/reds.jsonl` with the failed test's file and line, or else one row per file its output names, by the parser of `Gatehouse.Landing.findings/2`; a red that names no file SHALL keep one row without one.

#### Scenario: credo and compile reds carry their files {#coding-loop/FR-10396/S1}
- **GIVEN** a credo red in `lib/a.ex` line 12 and a compile warning in `lib/b.ex` line 12
- **WHEN** the gate records the red
- **THEN** reds.jsonl holds one row for each file with its line

### Requirement: `landing/FR-008` - a hotfix lands in minutes from any shell

`mix gatehouse.hotfix.land` SHALL run in the `test` environment, itself and
every `mix` it starts, unless `MIX_ENV` names another. It SHALL run no test
unless `--run-tests` (the tests the diff reaches) or `--tests FILE,...` asks,
and `--skip-tests` with either SHALL be a usage error. Before the fast-forward
push it SHALL run `mix gatehouse.openspec.tree_check` on the head when the
project has that task, and a red check SHALL push nothing and exit 15.

#### Scenario: a product whose gate code names a test-only module {#landing/FR-008/S1}
- **GIVEN** a product whose `lib/` gate module calls a module only `test/support` defines, on a hotfix branch
- **WHEN** `mix gatehouse.hotfix.land` runs from a shell with no `MIX_ENV`
- **THEN** the compile step is green, no test runs, and the remote's `main` is the branch head

#### Scenario: the default plan {#landing/FR-008/S2}
- **GIVEN** no flag
- **WHEN** the landing plans its steps
- **THEN** it skips the tests step and runs the tree check before the push
- **AND** `--run-tests` adds the tests step, and `--skip-tests --run-tests` is a usage error

### Requirement: `coding-loop/FR-10312` - a red the base already has is not the change's

When the finish gate of a change, or the gate of the merged tree at its landing, is red, the runner SHALL compare its failures with the base commit's: each failing step, and each failed test by its file and line, a test step standing for itself only when it named no failed test. A red whose every failure the base also has SHALL pass: the change lands, the runner records one `inherited_red` event naming the base commit and the shared failures, and keeps one open `red:SHA` item of the base for the orchestrator, the item of `coding-loop/FR-274`, as fix-forward work. Any other red SHALL stay the change's and go to its repair as before. A repair-main run's finish and landing follow the same rule.

#### Scenario: a red the base has lands {#coding-loop/FR-10312/S1}
- **GIVEN** a change whose finish gate fails `lint.comments`, and a base whose gate fails `lint.comments` too
- **WHEN** the runner grades the change
- **THEN** no repair runs, an `inherited_red` event names `lint.comments`, and the item `red:SHA` of the base is open

#### Scenario: a red the base lacks is repaired {#coding-loop/FR-10312/S2}
- **GIVEN** a change whose finish gate fails `lint.comments` once, and a green base
- **WHEN** the runner grades the change
- **THEN** no `inherited_red` event is recorded and a repair turn runs

#### Scenario: failures are steps and test ids {#coding-loop/FR-10312/S3}
- **GIVEN** a red with steps `affected` and `credo` and the failed test `a_test.exs:3`
- **WHEN** the base fails `credo` and `a_test.exs:3`
- **THEN** the shared failures are `credo` and `test:a_test.exs:3`; a failed test the base lacks shares none

### Requirement: `coding-loop/FR-10313` - the base's failures come from its recorded verdict, else one base run

The base's failures SHALL be those of the newest conclusive `gate_run` of the same gate on the base commit's tree in the last 14 days, recorded by another change's run or by a base run; a change's own run on that tree SHALL NOT count. With none, the runner SHALL grade the base once in a throwaway worktree on the gate's seat route and record it as a `gate_run` of task `base`, which later reads of the same base commit reuse.

#### Scenario: a recorded verdict is reused {#coding-loop/FR-10313/S1}
- **GIVEN** a `gate_run` of another change on the base's tree, red on `lint.comments`
- **WHEN** a change whose finish gate fails `lint.comments` is graded
- **THEN** the base is not run and an `inherited_red` event is recorded

### Requirement: `coding-loop/FR-1951` - the preflight extract reads the shipped schemas

When the extract of `coding-loop/FR-315` holds no `openspec/schemas`, the
preflight SHALL link it to the workflow schemas of the `gatehouse_openspec`
the product resolved, so a change on a shipped schema validates in the
extract as it does in the product's checkout.

#### Scenario: a change on a shipped schema with no schemas in the repository {#coding-loop/FR-1951/S1}
- **GIVEN** a base commit with no `openspec/schemas` and a change on `lagrange-minimal` with `skip_specs: true`
- **WHEN** the preflight runs for the change with the real `openspec` validation
- **THEN** it returns no reason

### Requirement: `landing/FR-009` - a batch of lane branches lands through one command

`mix gatehouse.hotfix.land BRANCH...` SHALL merge each named branch onto the remote's `main` in a clean clone, one batch at a time per repository, and SHALL skip a branch that conflicts, naming it and its files, while the others land. Before its one fast-forward push it SHALL rewrite the changed `merge=regenerate` files, commit the formatted files, compile with warnings as errors and run the static and OpenSpec checks; a red SHALL stop the push and name its step. When `main` moved it SHALL merge it and prove the result again, at most three times in all. The command of `land: [prove:]` SHALL be queued after the push and not waited on.

#### Scenario: two of three branches land {#landing/FR-009/S1}
- **GIVEN** three branches, the second in conflict with the first, the third with an unformatted file, and two that changed one generated file
- **WHEN** the batch lands
- **THEN** `main` holds the first and the third, formatted, with the generated file fresh, the second is named with its file, and the heavy check is queued for the landed commit

#### Scenario: main moves during the proof {#landing/FR-009/S2}
- **GIVEN** a batch whose compile runs while another commit reaches `main`
- **WHEN** the landing reads `main` again
- **THEN** it merges that commit, compiles again and pushes both

#### Scenario: nothing reaches main on a red {#landing/FR-009/S3}
- **GIVEN** a batch with a red compile, one with an unknown branch, and one started while another holds the repository
- **WHEN** each runs
- **THEN** `main` stays as it was, each names its cause, and no heavy check is queued

### Requirement: `coding-loop/FR-598` - the watch starts the lander when the queue holds an entry no one lands

At each tick, when the repository's land queue of `coding-loop/FR-155`
holds an entry without a live owner and no live lander holds its lock, the
watch SHALL start `mix gatehouse.land run` in its own unit, SHALL NOT wait
for it, and SHALL record one `lander_started` event naming the queue's
length. It SHALL start none while a live lander holds the lock, while
every entry has a live owner, or when the repository sets
`land: [auto: false]`.

#### Scenario: a queued entry starts one lander {#coding-loop/FR-598/S1}
- **GIVEN** a queue with one entry of branch `a` and no owner, and a free lander lock
- **WHEN** the watch ticks, and ticks again while the started lander holds the lock
- **THEN** the first tick starts one `mix gatehouse.land run` unit and records `lander_started` with length 1, and the second tick starts none

#### Scenario: no lander when the switch is off {#coding-loop/FR-598/S2}
- **GIVEN** the same queue and `land: [auto: false]`
- **WHEN** the watch ticks
- **THEN** no lander unit starts and no `lander_started` event is recorded

### Requirement: `coding-loop/FR-599` - a branch pushed to the mirror under the intake prefix joins the host's train

For a repository that sets `land: [intake: PREFIX]` (default none), the
watch SHALL at each tick fetch the mirror's heads under `PREFIX`, and for
each head not queued SHALL add a worktree for it under the loop's worktree
root and enqueue it with the change named by the `Change:` trailer of its
newest commit, else by the branch name after `PREFIX`. A new head of a
queued branch SHALL replace its entry in place. After the entry's outcome
is in the land log, the watch SHALL delete the branch on the mirror and
remove its worktree; a returned entry SHALL open one inbox item keyed by
the branch and head, naming the failed step and its first finding.

#### Scenario: a pushed lane is queued and landed {#coding-loop/FR-599/S1}
- **GIVEN** `land: [intake: "train/"]` and a mirror branch `train/x` whose newest commit has `Change: x`
- **WHEN** the watch ticks, the lander lands the entry, and the watch ticks again
- **THEN** the queue held one entry for `train/x` with change `x`, the mirror's `main` holds its merge, and `train/x` and its worktree are gone

#### Scenario: a returned lane opens one item {#coding-loop/FR-599/S2}
- **GIVEN** the same intake and a mirror branch `train/y` whose proof fails at step `prepush` with a test finding
- **WHEN** the lander returns it and the watch ticks twice
- **THEN** one inbox item names `train/y`, its head, step `prepush` and the finding, `train/y` is gone from the mirror, and the second tick opens no second item

### Requirement: `coding-loop/FR-600` - a landing pushes main alone and leaves green to the host's check

A landing that pushes SHALL send its merge to the remote's `main` alone, in
a leased push, whatever its finish gate was, and SHALL leave `green`, which
the host's check of `main` moves. A merge whose tree is not the graded tree
SHALL push nothing and fail the landing with the two trees named.

#### Scenario: a prepush landing leaves green to the host's check {#coding-loop/FR-600/S1}
- **GIVEN** a loop with `push: true`, `finish_gate: "prepush"` and a lane that grades green
- **WHEN** the lane lands
- **THEN** the remote's `main` names the merge and `green` is where it was

#### Scenario: a precommit landing leaves green {#coding-loop/FR-600/S2}
- **GIVEN** the same loop with `finish_gate: "precommit"`
- **WHEN** the lane lands
- **THEN** the remote's `main` names the merge and `green` is where it was

### Requirement: `coding-loop/FR-953` - queueing a branch supersedes the entries it already carries

When the lander queues an entry, it SHALL supersede in the same call every queued or held entry of the same repository whose head is an ancestor of the new entry's head, recording for each the new entry and the reason `descendant`. Before it forms a train, it SHALL drop every queued entry whose head is an ancestor of the base's `main`, recording the reason `merged`. An entry whose head is no ancestor SHALL be left as it is.

#### Scenario: a newer lane head supersedes its ancestor {#coding-loop/FR-953/S1}
- **GIVEN** a queued entry for `lane/a` at commit A and a branch `lane/a2` whose head descends from A
- **WHEN** `lane/a2` is queued
- **THEN** the entry for `lane/a` is superseded with the reason `descendant` naming the `lane/a2` entry, and one entry remains

#### Scenario: a merged entry never forms a train {#coding-loop/FR-953/S2}
- **GIVEN** a queued entry whose head an express landing has already brought to `main`
- **WHEN** the lander forms its next train
- **THEN** the entry is dropped with the reason `merged` and the train does not hold it

#### Scenario: a sibling is kept {#coding-loop/FR-953/S3}
- **GIVEN** two queued entries of one change whose heads are not ancestors of each other
- **WHEN** a third entry descending from only the first is queued
- **THEN** only the first is superseded

### Requirement: `coding-loop/FR-954` - a hold whose cause is a ref lifts when the cause lands

A hold SHALL record its cause as a branch, a commit or a change, or as text. After each landing, train or express, the lander SHALL lift every hold whose ref cause `main` now contains (a branch or commit an ancestor of `main`, a change archived or approved on `main`), requeue its entry with its first queued time, and record `unheld` with the landing. A hold whose cause is text SHALL stay until it is lifted by hand. A code loop SHALL not hold a task on a waiting run (`coding-loop/FR-363`) that it supersedes itself (`coding-loop/FR-1946`): at its start, before it reads which runs wait, it SHALL withdraw each waiting run whose change has a newer code loop than the run's own, and run the task.

#### Scenario: a hold on a branch lifts when it lands {#coding-loop/FR-954/S1}
- **GIVEN** an entry held with the cause `lane/fix` and a train that lands `lane/fix`
- **WHEN** the landing is recorded
- **THEN** the entry is queued again at its first queued time and the record names the train

#### Scenario: a text hold stays {#coding-loop/FR-954/S2}
- **GIVEN** an entry held with the cause text `owner decision pending`
- **WHEN** any train lands
- **THEN** the entry stays held

#### Scenario: a loop lifts a hold on a run it supersedes {#coding-loop/FR-954/S3}
- **GIVEN** change `x` whose loop ended `failed` with its run of task 2.1 waiting on an ask
- **WHEN** a new code loop of `x` starts
- **THEN** it records no `held` event, the waiting run is withdrawn as superseded by the new loop, and the new loop runs task 2.1

### Requirement: `coding-loop/FR-1574` - a train or loop clone registers every configured merge driver and a missing one refuses the merge

After each fetch, the lander SHALL register in each train clone, and a loop host in each loop clone, every row of `Gatehouse.MergeDrivers.config/1`. Before the first merge of a train, and before a loop's merge of main, a check SHALL compare the clone's `merge.NAME.driver` for each configured driver with the config and, for a missing or different one, SHALL refuse the merge with an event naming the driver and the clone.

#### Scenario: a fetch registers the record driver {#coding-loop/FR-1574/S1}
- **GIVEN** a clone whose config holds `merge.tasks` and `merge.regenerate` only
- **WHEN** the lander fetches into it
- **THEN** `merge.record.driver` is set and the clone's config holds every row of the config

#### Scenario: a missing driver is named before the merge {#coding-loop/FR-1574/S2}
- **GIVEN** a clone whose registration is read-only and holds no `merge.record` row
- **WHEN** the lander checks before a train's first merge
- **THEN** it refuses the merge with an event naming `record` and the clone, and no entry is held for a conflict

#### Scenario: twelve records merge without a conflict {#coding-loop/FR-1574/S3}
- **GIVEN** a clone fetched as in S1 and two lanes that each rewrote the `rehearsal.txt` of 12 changes
- **WHEN** the train forms
- **THEN** no conflict remains in those files

### Requirement: `landing/FR-012` - a landing refuses an agent's edit of a protected path, whoever lands it

Before its push, `mix gatehouse.hotfix.land` and `mix lagrange.ship` SHALL run the `readonly` and `test_integrity` guards over the whole range they push, judged as the work of an agent whatever `GATEHOUSE_ACTOR` the caller has. A finding SHALL keep its branch out of the landing and SHALL name the path, the guard and the way in: a commit of the person. A path whose every change in the range is a person's commit SHALL pass (`verification/FR-9121`). Other branches of the same call SHALL land.

#### Scenario: the orchestrator lands an agent's edit {#landing/FR-012/S1}
- **GIVEN** a branch whose commit, made without the hook, changes a path of `readonly:`
- **WHEN** the orchestrator lands it with either command
- **THEN** the branch is named with the path and the guard, and `main` stays without it

#### Scenario: a person's edit lands {#landing/FR-012/S2}
- **GIVEN** a branch whose only change of a path of `readonly:` is a person's commit
- **WHEN** the orchestrator lands it with either command
- **THEN** `main` holds it

### Requirement: `landing/FR-013` - a shipped skill names a landing command every product has

A line of a skill gatehouse_openspec ships that tells an agent to land SHALL name `mix gatehouse.hotfix.land`. A `mix lagrange.*` task that lands branches and is defined only in the platform's `ops/` (`lagrange.ship`, `lagrange.land`) SHALL stand in a shipped skill only on a line that also names the command a product has.

#### Scenario: a skill names only the platform's command {#landing/FR-013/S1}
- **GIVEN** the shipped skills and the landing tasks defined in `ops/lib/mix/tasks/`
- **WHEN** the skill tests read them
- **THEN** a line naming such a task without `mix gatehouse.hotfix.land` fails, with its file and line

### Requirement: `landing/FR-010` - a landing passes the hooks whatever clone it runs in

`mix gatehouse.hotfix.land`, `mix lagrange.ship`, `mix lagrange.land --batch` and `mix gatehouse.lane.push` SHALL set `core.hooksPath` of the clone they work in to gatehouse's hooks. Before its push `mix gatehouse.hotfix.land` SHALL run the commit hook's guards over the whole range it pushes, and a red SHALL stop the push and name its finding.

#### Scenario: a fresh clone gets its hooks {#landing/FR-010/S1}
- **GIVEN** a clone with no `core.hooksPath`
- **WHEN** a branch lands from it
- **THEN** the clone's `core.hooksPath` names gatehouse's hooks

#### Scenario: a range no hook has seen {#landing/FR-010/S2}
- **GIVEN** a branch whose commit the commit hook would have refused
- **WHEN** the batch lands
- **THEN** the guards name it and `main` stays without it

### Requirement: `landing/FR-011` - a dry run answers for each branch, and a red branch stays out

`mix gatehouse.hotfix.land BRANCH... --dry-run` SHALL merge and prove the branches as a landing does, push nothing, and print one line per branch: merged with its commit count and the tests that cover it, in conflict with its files, red with its step, or held by `main`. When a batch is red, each branch SHALL be merged and proved by itself, a red one SHALL be left out and named, and the others SHALL land. A branch whose every commit is on `main` by patch id SHALL count as held.

#### Scenario: one line per branch {#landing/FR-011/S1}
- **GIVEN** a branch with a test, one without, and one in conflict
- **WHEN** the dry run ends
- **THEN** each has its line and `main` did not move

#### Scenario: a red branch stays out {#landing/FR-011/S2}
- **GIVEN** two branches, one of which is red in a static check
- **WHEN** the batch lands
- **THEN** `main` holds the green one, and the red one is named with its step

#### Scenario: a branch on main under another hash {#landing/FR-011/S3}
- **GIVEN** a branch whose commit was cherry-picked onto `main`
- **WHEN** the batch reads it
- **THEN** it is named as held and not merged
