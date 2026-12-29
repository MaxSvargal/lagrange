## ADDED Requirements

### Requirement: `coding-loop/FR-611` - a claim lapses when its branch lands on the mirror's main or stops getting commits

Each take and refresh of a claim on `refs/claims/<change>`
(`coding-loop/FR-241`, `coding-loop/FR-344`, `coding-loop/FR-391`) SHALL
record in the ref the holder branch's commit at that moment as `head` and,
at the first take, the mirror's `main` commit as `base`. A claim whose
`head` differs from its `base` and is reachable from the mirror's `main`
SHALL count as none, with the reason `merged`, once the report of its lane
in the host's `lane_reports` ends the lane (its last marker is `NAME-DONE`,
`NAME-FAILED` or an ending of the steward), or once it was not refreshed for
`claim_lapse`. A landed hand-back alone SHALL free no change. A claim not refreshed
for `claim_lapse` SHALL count as none with the reason `idle`. A claim whose
holder begins with `freeze/` SHALL lapse by neither rule. When the watch
first reads a claim that lapsed by either rule, it SHALL delete the ref
under the lease of `coding-loop/FR-241` and record one `claim_lapsed`
event naming the change, the holder, the reason and, for `merged`, the
`head`; for `idle` it SHALL also open the inbox item of
`coding-loop/FR-344`, and for `merged` it SHALL open none. No person
command SHALL be needed for either lapse.

#### Scenario: a landed branch drops its claim {#coding-loop/FR-611/S1}
- **GIVEN** a claim on C by `lane/x` taken at mirror `main` commit M0 and last refreshed with `head` H1, a mirror `main` that now holds H1, and a lane report that ends in `x-DONE H1`
- **WHEN** the watch ticks
- **THEN** `refs/claims/C` is gone, one `claim_lapsed` event names C, `lane/x`, `merged` and H1, no inbox item is opened, and the start rule decides C as unclaimed

#### Scenario: a claim with no commit yet does not count as landed {#coding-loop/FR-611/S2}
- **GIVEN** a claim on C by `lane/y` taken a minute ago, whose `head` equals its `base` M0, which the mirror's `main` holds
- **WHEN** the watch ticks
- **THEN** the claim holds and no event is recorded

#### Scenario: a branch that lands then goes on keeps its claim {#coding-loop/FR-611/S3}
- **GIVEN** the claim of S1 refreshed after the landing with `head` H2, a commit the mirror's `main` does not hold
- **WHEN** the watch ticks
- **THEN** the claim holds, named by `lane/x` with `head` H2

#### Scenario: an idle claim lapses with its reason {#coding-loop/FR-611/S4}
- **GIVEN** a claim on C by `lane/z` whose last refresh is seven hours old under the default `claim_lapse`, and whose `head` is not on the mirror's `main`
- **WHEN** the watch ticks twice
- **THEN** one `claim_lapsed` event names `idle`, one inbox item of `coding-loop/FR-344` names C, and the second tick adds neither

#### Scenario: a landed hand-back keeps the claim of a lane that works on {#coding-loop/FR-611/S5}
- **GIVEN** the claim of S1 five minutes old, and a report that ends in `x-READY H1`, or no report
- **WHEN** the watch ticks, and ticks again once the claim was not refreshed for seven hours
- **THEN** the first tick keeps the claim and starts nothing, and the second drops it as `merged` with no inbox item

### Requirement: `coding-loop/FR-612` - a commit that works on a change claims it for its branch

Gatehouse SHALL ship a `post-commit` hook beside its others, and the
command `mix gatehouse.githooks.hook post-commit` that the hook runs, so a
product that keeps hooks of its own calls the same command from its
`post-commit`. When the product names a claim command in
`.gatehouse.exs` `githooks: [claim: CMD]`, and the new commit is not
reachable from the mirror's `main`, and it either changes
`openspec/changes/<C>/tasks.md` for a change C not under `archive/` or
carries the trailer `Change: C`, the hook SHALL start `CMD --branch NAME C`
detached from the commit, once per such C, where NAME is the checkout's
branch, or `main@<host>` when the branch is the default branch, and SHALL
exit 0 within one second whatever the command does, writing its output to
`gatehouse/claim.log` under the common git directory. The hook SHALL do
nothing in a run of the loop's runner (`LAGRANGE_LOOP_RUN` set), on a
detached `HEAD`, and when no claim command is named. Lagrange's
`mix lagrange.loop claim --auto --branch NAME C` SHALL take the claim when
none is held, refresh it with the commit as `head` when NAME holds it,
and, when another holder holds it, take nothing, record one
`claim_conflict` event and open one orchestrator inbox item naming C, both
holders and the commit, and exit 0.

#### Scenario: a person's commit on local main claims the change {#coding-loop/FR-612/S1}
- **GIVEN** a product checkout on `main` with `githooks: [claim: "mix lagrange.loop claim --auto"]`, and a commit that ticks a task in `openspec/changes/C/tasks.md` and is not on the mirror's `main`
- **WHEN** the commit is made
- **THEN** the commit returns within one second, and `gatehouse/claim.log` shows `mix lagrange.loop claim --auto --branch main@<host> C` started

#### Scenario: commits the hook leaves alone {#coding-loop/FR-612/S2}
- **GIVEN** the checkout of S1
- **WHEN** a commit touches no change's `tasks.md` and has no `Change:` trailer, or a commit runs with `LAGRANGE_LOOP_RUN` set, or the product names no claim command
- **THEN** no claim command starts

#### Scenario: an automatic claim takes or refreshes {#coding-loop/FR-612/S3}
- **GIVEN** an approved change C with no claim, and a change D claimed by `lane/x` an hour ago
- **WHEN** `mix lagrange.loop claim --auto --branch lane/x C` and `mix lagrange.loop claim --auto --branch lane/x D` run after a commit H on `lane/x`
- **THEN** both refs are held by `lane/x` with `head` H, and the watch starts no loop of C or D

#### Scenario: an automatic claim never takes from another holder {#coding-loop/FR-612/S4}
- **GIVEN** a change C claimed by the watch for a running loop
- **WHEN** `mix lagrange.loop claim --auto --branch main@laptop C` runs
- **THEN** the claim still names the watch, the command exits 0, and one `claim_conflict` event and one orchestrator inbox item name C, the watch, `main@laptop` and the commit; a second run adds no second item

### Requirement: `coding-loop/FR-613` - an unmerged pushed branch that works on a change holds it

On each tick the watch SHALL read the mirror's branch refs other than its
default branch and the loop's own run branches, and for each branch whose
tip is not reachable from the mirror's `main` and whose tip commit is
younger than `claim_lapse`, SHALL list the changes C whose
`openspec/changes/<C>/tasks.md` a commit of `main..tip` other than a merge
changes, so what the branch merged from `main` holds nothing. The start rule SHALL treat each such C as claimed
by that branch, starting no loop and no plan run of it, and `status` SHALL
list it with the branch and `pushed`. The watch SHALL read a branch's
changes once per tip commit. A branch claim SHALL write no ref and SHALL
end when its tip is reachable from `main` or ages past `claim_lapse`, or
when `main` already holds its work: merging the tip into `main` would
change no file, or `main` holds the patch of each commit between `main` and
the tip, or a `Progress: SHA` line of the change's `tasks.md` on `main` names
it (`coding-loop/FR-10011/S4`), and a merge among them adds no edit of its own. The same
test SHALL decide the `merged` lapse of `coding-loop/FR-611` and the
hand-back branches of `coding-loop/FR-10011`; a ref it cannot read SHALL
count as not landed.

#### Scenario: a pushed lane holds its change {#coding-loop/FR-613/S1}
- **GIVEN** an approved, prioritized change C with no claim ref, and a branch `lane/c` on the mirror, unmerged, last commit an hour ago, that ticks a task of C
- **WHEN** the watch ticks
- **THEN** no loop of C starts and `status` lists C held by `lane/c` with `pushed`

#### Scenario: a merged or stale branch holds nothing {#coding-loop/FR-613/S2}
- **GIVEN** the change of S1, and `lane/c` either merged into `main` or with its last commit seven hours old
- **WHEN** the watch ticks
- **THEN** the start rule decides C as unclaimed

#### Scenario: a branch is read once per tip {#coding-loop/FR-613/S3}
- **GIVEN** the branch of S1 with an unchanged tip
- **WHEN** the watch ticks three times
- **THEN** it diffs the branch once

#### Scenario: a branch whose work main holds holds nothing {#coding-loop/FR-613/S4}
- **GIVEN** the branch of S1 after its commit was cherry-picked onto `main`, and then the branch with one more commit that a `Progress: SHA` line of C's `tasks.md` on `main` names
- **WHEN** the watch reads the mirror each time
- **THEN** the branch holds C in neither case, though its tip is not reachable from `main`

#### Scenario: a branch that merged main holds only its own changes {#coding-loop/FR-613/S5}
- **GIVEN** a branch that ticked a task of C, merged a `main` that ticked D, and then ticked a task of E, while `main` merged the branch's first commit, so the two have two merge bases
- **WHEN** the watch reads the mirror, and reads it again after the last commit was cherry-picked onto `main`
- **THEN** the branch holds E alone, and then nothing

### Requirement: `coding-loop/FR-10145` - landing a lane archives its branch

After a landing pushes `main` (`mix lagrange.ship`, `coding-loop/FR-256`, and
the landing batch), each landed branch whose head on `origin` is reachable
from `origin`'s `main` SHALL move on `origin` from `refs/heads/BRANCH` to
`refs/archive/BRANCH` in one atomic push leased on that head, so no reader of
lane branches (`coding-loop/FR-613`, `coding-loop/FR-10011`) sees it as work
in flight. A branch whose head on `origin` `main` does not hold SHALL stay,
with one line naming it; a failed move SHALL print one line and SHALL NOT
change the landing.

#### Scenario: a landed branch moves to the archive and one with more work stays {#coding-loop/FR-10145/S1}
- **GIVEN** `lane/x` and `lane/y` on `origin`, both merged into a pushed `main`, and then one more commit pushed to `lane/y`
- **WHEN** the landing prunes `lane/x` and `origin/lane/y`
- **THEN** `origin` holds `refs/archive/lane/x` at its head and no `refs/heads/lane/x`, keeps `refs/heads/lane/y`, and one line says `lane/y` is not on main

### Requirement: `coding-loop/FR-614` - a running loop stops and keeps its work when the base closes its task

On each tick, for each live code loop whose open task run's task is ticked
in the base's `tasks.md` of its change, or whose change is under
`openspec/changes/archive/` on the base, the watch SHALL stop the loop as
`mix lagrange.loop stop --loop ID --by watch --reason superseded --release`
does (`coding-loop/FR-395`): the run's worktree and branch stay, the run
ends `parked`, and the claim is dropped. It SHALL record one `superseded`
event naming the change, the task and the base commit that closed it, and
`coding-loop/FR-275` SHALL NOT count the stop as a person's intervention.
This SHALL be the one update that does not wait for a task boundary
(`coding-loop/FR-042`). The next start of the change SHALL begin from the
base with the stopped run's branch merged in, so its task commits that the
base lacks are kept; a conflict SHALL park the change with an ask naming
the files, as `coding-loop/FR-042` does. When the base ticks every task,
the change SHALL go to the archive run of `coding-loop/FR-269`.

#### Scenario: a task closed on main stops the loop on it {#coding-loop/FR-614/S1}
- **GIVEN** a live loop of C on task 2.1 with task 1.1 committed on its branch, and a base commit B that ticks 2.1 in C's `tasks.md`
- **WHEN** the watch ticks
- **THEN** the loop's unit is stopped, its worktree and branch with 1.1's commit remain, one `superseded` event names C, 2.1 and B, `refs/claims/C` is gone, and the intervention count is unchanged

#### Scenario: the next run keeps the stopped branch's tasks {#coding-loop/FR-614/S2}
- **GIVEN** the state after S1, with tasks 1.1 and 3.1 open on the base
- **WHEN** the watch starts C again
- **THEN** the new run's branch holds B and 1.1's commit, 1.1 counts as done, and the first task run is 3.1

#### Scenario: other base commits wait for the boundary {#coding-loop/FR-614/S3}
- **GIVEN** a live loop of C on task 2.1, and a base commit that edits C's `proposal.md` and ticks no task the loop is on
- **WHEN** the watch ticks
- **THEN** the loop runs on and the update is queued as `coding-loop/FR-042` says

### Requirement: `coding-loop/FR-615` - the watch reads finished work from the mirror's main even when its base lags

When the loop's base is a branch other than the mirror's `main` (the
server loops follow `green`), the watch SHALL read each change's tasks,
its archive state and the `head` tests of `coding-loop/FR-611` and
`coding-loop/FR-613` from the mirror's `main`, and the stop of
`coding-loop/FR-614` from either the base or the mirror's `main`. It SHALL
start no code loop, plan run or claim for an approved change whose every
task is ticked, or which is archived, on the mirror's `main`; such a change
SHALL wait with the reason `finished on main, base N commits behind` until
the base holds the commit that finished it, and then go to the archive
run of `coding-loop/FR-269` when it is not archived. `mix lagrange.loop
status` SHALL show `green N commits behind main` when the base is behind
the mirror's `main`, with the age of the base's tip, and `status --json`
SHALL carry `base_behind` with N and the age. The watch SHALL open one
orchestrator inbox item when the base stays behind for longer than
`base_lag_max` (default 3 hours), naming N, the base's tip and
`lagrange-green-failed` when that file exists, and SHALL close it when the
base catches up.

#### Scenario: a change finished on main is not started from a lagging green {#coding-loop/FR-615/S1}
- **GIVEN** a loop whose base `green` is 50 commits behind the mirror's `main`, and an approved change C whose every task is ticked on `main` and open on `green`
- **WHEN** the watch ticks
- **THEN** no code loop, plan run or claim of C starts, C waits with `finished on main, base 50 commits behind`, and `status` shows `green 50 commits behind main`

#### Scenario: the archive run starts once green holds the finish {#coding-loop/FR-615/S2}
- **GIVEN** the state of S1, after `green` moves to the mirror's `main`
- **WHEN** the watch ticks
- **THEN** the archive run of C starts, `status` shows no lag line, and the lag item is closed

#### Scenario: a long lag opens one item {#coding-loop/FR-615/S3}
- **GIVEN** a `green` behind `main` for four hours under the default `base_lag_max`
- **WHEN** the watch ticks twice
- **THEN** one orchestrator inbox item names the number of commits and the tip of `green`

### Requirement: `coding-loop/FR-616` - no task run starts while the change's dependencies are unmet, whoever started the loop

Before each task run, and not only in the watch's start rule
(`coding-loop/FR-015`), the runner SHALL check every `depends_on` of the
run's change on the run's base. When a dependency is neither met
(`verification/FR-1293`) nor queued for landing (`coding-loop/FR-558`),
the runner SHALL start no agent session, SHALL park the change with the
cause `dependency` naming each such dependency and its count of open
tasks, and SHALL record one `dependency_wait` event. This SHALL hold for a
loop started by the watch, by `mix lagrange.loop run CHANGE`, by the
resume of `coding-loop/FR-346` and by a restart after a park. The watch
SHALL start the change again only at a base commit where every dependency
is met or queued.

#### Scenario: a resumed loop with an unmet dependency runs no session {#coding-loop/FR-616/S1}
- **GIVEN** an approved change C with `depends_on: [D]`, D approved with five open tasks, none of them in the landing queue, and a parked run of C
- **WHEN** the loop of C is resumed, and when `mix lagrange.loop run C` runs
- **THEN** no agent session starts, C is parked with the cause `dependency` naming D and `5 open tasks`, and one `dependency_wait` event is recorded per start

#### Scenario: a met dependency lets the task run {#coding-loop/FR-616/S2}
- **GIVEN** the change of S1 after D is archived on the base
- **WHEN** the watch ticks
- **THEN** C starts and its first task run begins

### Requirement: `coding-loop/FR-617` - a task waits for the earlier groups of its tasks.md unless its marker says otherwise

In the dependency order of `coding-loop/FR-348`, a task with no `{after:
...}` marker SHALL also depend on every task of each earlier `## N.` group
of its `tasks.md`, so the groups run in their written order and the tasks
of one group may run in any order the other rules allow. A task with an
`{after: ...}` marker SHALL depend on the tasks it names and on those the
other rules of `coding-loop/FR-348` give, and not on earlier groups as a
whole; `{after: none}` SHALL mean no group dependency. Among ready tasks
the runner SHALL take the first in `tasks.md` order when affinity ties or
no session is open. `mix lagrange.loop run --dry-run` SHALL print the
group a task waits on.

#### Scenario: a later wave waits for the first {#coding-loop/FR-617/S1}
- **GIVEN** a change whose `tasks.md` has groups 1 to 4 with no `{after:}` markers, every task open, and task 4.1 sharing no path with groups 1 to 3
- **WHEN** the runner picks the first task of a session
- **THEN** it picks 1.1, and 4.1 is not ready until every task of groups 1 to 3 is closed or skipped

#### Scenario: a marker opts a task out of the group order {#coding-loop/FR-617/S2}
- **GIVEN** the change of S1 with `{after: 1.1}` on task 3.1
- **WHEN** 1.1 closes
- **THEN** 3.1 is ready while 2.1 is still open, and `--dry-run` prints 4.1 waiting on group 3

## MODIFIED Requirements

### Requirement: `coding-loop/FR-269` — the loop archives a change that arrives finished

When a change whose `tasks.md` holds at least one task and every task
ticked on the base is to be finished, the loop SHALL NOT start a coder, a
reviewer or the radius's `finish:` commands for it, and the watch SHALL
NOT start a code loop for it. The watch SHALL start an archive run of the
change instead, and a code loop that starts on such a change (`mix
lagrange.loop run CHANGE`) SHALL do the same work. The archive run SHALL
park the change with an inbox item naming each reason
`Gatehouse.OpenSpec.ArchiveReady` gives, when it gives one. Otherwise it
SHALL archive the change with the archive command of
`verification/FR-1301`, run the product's archive steps
(`coding-loop/FR-270`), and judge the archived tree with the
`archive_gate` (default: `openspec validate --strict` of the archived
specs and `mix gatehouse.openspec.check`), not with `finish_gate`. A step
of `finish_gate` whose input key (`gates/FR-030`, `testing/FR-1343`) the
archive diff leaves unchanged SHALL count as passed by the base's pass;
when the archive diff changes a file such a key reads, those steps SHALL
run as well. A green archive run SHALL land the archive commit on the base
(`coding-loop/FR-032`), and a refused archive or a red gate SHALL go to a
repair run as `coding-loop/FR-020` does. An archive run SHALL use no coder
slot and at most one SHALL run per repository at a time.

The watch SHALL start the archive run when the change is approved, even
after a code loop of it ran, at most once per base commit, and SHALL leave
it waiting while an open person item of the inbox names it. A `critical`
change with every task ticked SHALL NOT be started by the watch; it SHALL
wait with a person item naming `mix lagrange.loop run CHANGE`.

#### Scenario: a change ticked on the base is archived and lands without a coder {#coding-loop/FR-269/S1}
- **GIVEN** a base holding an approved change whose every task is ticked and whose code is on the base
- **WHEN** a code loop runs the change
- **THEN** no coder or reviewer session starts, the base holds an archive commit and a merge commit naming the change, the change is under `openspec/changes/archive/`, and the loop's log holds `archived` and `landed` for it

#### Scenario: a reason against the archive parks the change with it {#coding-loop/FR-269/S2}
- **GIVEN** a change of S1 with an SCR that has no decision
- **WHEN** a code loop runs the change
- **THEN** the base is unchanged and an open person item names the change and the undecided SCR

#### Scenario: a red landing gate on the archived tree goes to a repair, then lands {#coding-loop/FR-269/S3}
- **GIVEN** a change of S1 whose `archive_gate` fails on the archived tree and passes after one coder run
- **WHEN** a code loop runs the change
- **THEN** one repair task `finish-1` runs with the gate's findings, and the change lands after it

#### Scenario: the watch starts a finished change again on a new base commit {#coding-loop/FR-269/S4}
- **GIVEN** an approved change with every task ticked, an archive run of it that ran at an earlier base commit, and no open person item naming it
- **WHEN** the start rule decides at a new base commit
- **THEN** an archive run of the change starts and no code loop; at a base commit where one already started, or while a person item names it, it waits with the reason

#### Scenario: a finished critical change waits on a person {#coding-loop/FR-269/S5}
- **GIVEN** an approved `critical` change with every task ticked
- **WHEN** the watch ticks
- **THEN** the change does not start and an open person item names it and `mix lagrange.loop run`

#### Scenario: an archive that touches only specs runs no code step {#coding-loop/FR-269/S6}
- **GIVEN** a finished change whose archive diff changes only files under `openspec/`, a base with a recorded `finish_gate` pass, and a `finish_gate` whose test, lint and build steps read no `openspec/` file
- **WHEN** the archive run judges the archived tree
- **THEN** only the `archive_gate` steps run, the test, lint and build steps are reported as reused from the base's pass, and the change lands

#### Scenario: an archive that changes a file a code step reads runs that step {#coding-loop/FR-269/S7}
- **GIVEN** a finished change whose archive steps rewrite a file under `test/` that the `test` step's key reads
- **WHEN** the archive run judges the archived tree
- **THEN** the `archive_gate` steps and the `test` step run, and the other code steps are reused from the base's pass
