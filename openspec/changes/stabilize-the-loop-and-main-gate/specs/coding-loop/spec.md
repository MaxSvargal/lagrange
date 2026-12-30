## MODIFIED Requirements

### Requirement: `coding-loop/FR-249` — one command lands branches up to the push

`mix lagrange.land BRANCH... [--name NAME]` SHALL fetch `origin`, refuse
before creating anything a BRANCH that does not resolve, and make the
worktree `land/NAME` from `origin/main` at `<repo>-wt/land-NAME` through
the lane worktree command of `testing/FR-1109`, so it starts from the
invoking checkout's build. NAME defaults to the first BRANCH's last path
segment. In that tree it SHALL run `git merge --no-edit` for each BRANCH
in order, then one `mix prepush` with `GATEHOUSE_ACTOR=orchestrator` and
no keep-going, then fetch `origin` and check that `origin/main` is an
ancestor of the tree's head. The prepush SHALL run `--since
origin/green` when `origin/green` is the commit `origin/main` was at
when it merged, and whole otherwise. When every step passes it SHALL print
one atomic push of the tree's head to both `main` and `green`, each with
a lease on the commit it read (`git -C <tree> push --atomic
--force-with-lease=refs/heads/main:<main>
--force-with-lease=refs/heads/green:<green> origin HEAD:main HEAD:green`,
without the `green` lease when `origin/green` is absent), and push
nothing. The first failing step SHALL stop it with the step, the tree and
the fix. Run again with the same NAME, it SHALL reuse the tree on
`land/NAME`, so a fix made there continues the landing.

#### Scenario: a green landing prints the push {#coding-loop/FR-249/S1}
- **GIVEN** an `origin` whose `green` equals its `main`
- **WHEN** `mix lagrange.land lane/one lane/two` runs and every step passes
- **THEN** `land/one` holds both branches, one `mix prepush --since` the old `main` ran there as the orchestrator, the output names one atomic push of `HEAD` to `main` and `green` with both leases, and `origin`'s `main` and `green` are unchanged

#### Scenario: a red gate stops the landing {#coding-loop/FR-249/S2}
- **WHEN** `mix prepush` fails in the tree
- **THEN** the command fails naming `mix prepush`, the tree and the fix, prints no push, and the same command run again after the fix reuses the tree and passes

#### Scenario: origin/main moved during the gates {#coding-loop/FR-249/S3}
- **WHEN** `origin`'s `main` gains a commit the tree lacks while the prepush runs
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: an unknown branch or a conflict {#coding-loop/FR-249/S4}
- **WHEN** a BRANCH does not resolve, or a BRANCH conflicts with the ones merged before it
- **THEN** an unknown BRANCH fails before any tree is created, and a conflict fails naming the branch and the commit that concludes the merge, before the prepush runs

#### Scenario: a main ahead of green is proved whole {#coding-loop/FR-249/S5}
- **GIVEN** an `origin` whose `main` is one commit ahead of `green`
- **WHEN** `mix lagrange.land lane/one` runs and the prepush passes
- **THEN** the prepush ran with no `--since`, and the printed push moves `main` and `green` to the tree's head

### Requirement: `coding-loop/FR-251` — landing merges a moved main before and after the gates

`mix lagrange.land` SHALL fetch `origin` and merge `origin/main` into
the landing tree after the branches and before the prepush. When
`origin/main` has moved once the prepush passes, it SHALL merge it again
and rerun the prepush on the new tree, for at most two prepush rounds,
and then stop with the merge of `origin/main` as the fix. A merge of
`origin/main` that conflicts SHALL be aborted and SHALL stop the command
with the conflicting paths and the fix before the prepush runs. It SHALL
print the push command only when `origin/main` is an ancestor of the
tree after the last round, and push nothing.

#### Scenario: main moved before the gates {#coding-loop/FR-251/S1}
- **WHEN** `origin`'s `main` gains a commit before `mix lagrange.land` runs
- **THEN** the land tree holds that commit, the prepush ran once, and the push command is printed

#### Scenario: main moved during the gates {#coding-loop/FR-251/S2}
- **WHEN** `origin`'s `main` gains a commit while the prepush runs and it merges cleanly
- **THEN** the tree holds that commit, the prepush ran a second time there, and the push command is printed

#### Scenario: main keeps moving {#coding-loop/FR-251/S3}
- **WHEN** `origin`'s `main` gains a commit during each of two prepush rounds
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: main conflicts with the tree {#coding-loop/FR-251/S4}
- **WHEN** `origin/main` conflicts with the tree
- **THEN** the merge is aborted, the command fails naming the conflicting paths, and no prepush runs

### Requirement: `coding-loop/FR-032` — a branch lands on the base one at a time

Landing a branch on the base SHALL rebase the branch on the base head
OLD, run the finish gate (`coding-loop/FR-021`) on it, make one merge
commit M with parents OLD and the graded head NEW (`git merge --no-ff`,
so M's tree is NEW's tree), whose subject names the change, and move the
base from OLD to M in one compare-and-swap: `git update-ref
refs/heads/BASE M OLD`, or, when a checkout has the base checked out,
`git -C CHECKOUT merge --ff-only M`, so that checkout's files follow.
When the swap fails because the base moved, the branch SHALL be rebased
on the new head and graded again before another swap. The loop SHALL
write the finish gate's verdict on each landed M to the one verdict
record `hand-back-a-lane-after-a-trial-merge` keeps (`testing/FR-1034`),
keyed by the tree hash the gate passed on, and SHALL keep no verdict
record of its own; the run event names M and that tree hash. When the
loop pushes the base and the base is `main`, it SHALL push M to `main`
and to `green` in one atomic push, each with a lease on the commit it
last fetched, and a refused lease SHALL be a moved base. A rebase
conflict, a failing gate, or a person's uncommitted change in the base's
checkout that blocks the fast-forward SHALL leave the base unchanged and
hand the conflicting hunks, the findings or the files back to the caller.

#### Scenario: two landings at once {#coding-loop/FR-032/S1}
- **GIVEN** two changes whose reviewers pass in the same minute
- **WHEN** both finishes land
- **THEN** the second's swap fails or waits on the first's, it rebases on the base the first moved, and its gate runs after that rebase

#### Scenario: a red gate after the rebase {#coding-loop/FR-032/S2}
- **WHEN** the finish gate fails on a rebased branch
- **THEN** the base is unchanged, no head is recorded, and the caller holds the findings

#### Scenario: the base checked out {#coding-loop/FR-032/S3}
- **GIVEN** a person's checkout with the base checked out and a clean tree
- **WHEN** a finish lands
- **THEN** that checkout's HEAD is the landed head and `git status` in it is clean

#### Scenario: one merge commit per change {#coding-loop/FR-032/S4}
- **GIVEN** a change whose branch holds four task commits and an archive commit
- **WHEN** the finish lands
- **THEN** the base's first-parent history gains exactly one commit, a merge whose subject names the change and whose tree equals the graded head's tree

#### Scenario: the landed main is green at once {#coding-loop/FR-032/S5}
- **GIVEN** a bare `origin` whose `main` and `green` are OLD, and a loop configured to push
- **WHEN** a finish lands M, and in a second run another push moved `origin`'s `main` after the fetch
- **THEN** `origin`'s `main` and `green` are both M after one push; in the second run neither moves, and the branch is rebased and graded again

### Requirement: `coding-loop/FR-021` — the loop refuses to spend on a start that cannot finish

Before the first coder turn of a change, the loop SHALL check and refuse,
naming each failed check: the change fails `openspec validate --strict`;
the base ref is missing; a tool the product's settings name is missing;
the coder's environment holds a variable matching the product's
`forbidden_env` patterns; the loop's database is unreachable; a
`critical` change whose `finish: [critical:]` names no
`mix gatehouse.mutate` command. The preflight SHALL NOT run the finish
gate and SHALL NOT refuse over the state of the base: a base is proven
when it is `refs/remotes/origin/green` or an ancestor of it, and the
landing's finish gate (`coding-loop/FR-032`) proves the rest.
A refusal SHALL spend no coder turn and SHALL be a run event.

#### Scenario: a credential in the environment {#coding-loop/FR-021/S1}
- **GIVEN** `forbidden_env: ["PROD_*"]` and `PROD_DATABASE_URL` set
- **WHEN** a person runs a change
- **THEN** the loop refuses naming the variable, not its value, and no coder turn ran

#### Scenario: a red base {#coding-loop/FR-021/S2}
- **GIVEN** a base whose head fails the finish gate and is not `origin/green`
- **WHEN** a person runs a change
- **THEN** the preflight calls no finish gate, refuses nothing over the base, and the first coder turn starts

#### Scenario: a critical change without mutants {#coding-loop/FR-021/S3}
- **GIVEN** `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** a person runs a `critical` change
- **THEN** the loop refuses naming `finish: [critical:]`, and no coder turn ran

#### Scenario: a recorded base {#coding-loop/FR-021/S4}
- **GIVEN** a base whose head the loop recorded when it landed a change
- **WHEN** a person runs a change
- **THEN** no scratch worktree is graded, and the first coder turn starts

### Requirement: `coding-loop/FR-261` - a loop on main starts from green

When a loop starts with no base given, or with the base `main` or `origin/main`, and the checkout has `refs/remotes/origin/green` whose `openspec/changes/<change>` is the same as on that base for every change the loop runs and for every change their `depends_on` on the base names, a number naming each change whose id starts with it and `-`, the runner SHALL cut the loop's branches from `origin/green` and print that it starts from green. While a loop started from `origin/green`, the merge of a moved base before a turn (`coding-loop/FR-253`) SHALL merge `origin/green`, not the base, so a coder works only on proven commits; the base comes in when the loop lands, which rebases onto it and grades the result. The loop SHALL land on and diff against the base as before. A base given other than `main` or `origin/main`, a checkout without `origin/green`, or a change or a dependency that differs on `origin/green` SHALL leave the base as given. No start path SHALL prove a base, wait on another prover of it, or keep a record of base proofs.

#### Scenario: a loop on main starts from green {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, and another with the base `main`
- **THEN** each cuts its branch from `origin/green`, prints that it starts from green, and calls no finish gate before its first turn; given the base as the commit of `main`, or with the change edited on `main` only, the branch is cut from that base and still no finish gate runs

#### Scenario: a loop from green brings green, not main {#coding-loop/FR-261/S2}
- **GIVEN** a loop of two tasks started from `origin/green` while `main` is ahead of it
- **WHEN** a commit lands on `main` during the first task, and in a second run `origin/green` also moves to it
- **THEN** the second task's turn sees neither commit of `main` and no base merge is recorded; in the second run it sees both, and the base merge names `origin/green`

#### Scenario: a dependency archived on main since green keeps main {#coding-loop/FR-261/S3}
- **GIVEN** open change 12-ledger with a task on `lib/b/ledger.ex`, change c depending on it with a task on the same file, and `origin/green` at main
- **WHEN** c's loop starts with the dependency named `12-ledger` or `12` and archived on main after green, or open, or the dependency named `99-gone`, which names no change
- **THEN** the archived dependency starts from `main` and holds no task; the open one starts from `origin/green` and holds c's task as held by its dependency 12-ledger, which has not landed; the dangling one starts from `origin/green` and holds nothing

### Requirement: `coding-loop/FR-012` — the machine's limits hold the next turn, never the current one

`mix lagrange.loop limits` SHALL show and set the most loops the watch
runs at once on the machine; an unset limit SHALL show the default of
`coding-loop/FR-321`, marked as a default. The loop SHALL start a coder
turn only when the `lanes:` of its host or account leave room
(`coding-loop/FR-140`), and otherwise wait, marked in `status` with what
holds it. Neither limit SHALL cut short a turn in progress. A loop's wait for a
turn slot or a gate check's wait for a heavy-run slot (`testing/FR-935`)
SHALL last at most 60 minutes; when it runs out the loop SHALL record the
wait as a run event naming what held it, keep its branch, and exit with
status 75, and its unit (`coding-loop/FR-262`) SHALL start it again from
that branch.

#### Scenario: one turn at a time {#coding-loop/FR-012/S1}
- **GIVEN** `lanes:` set to 1, and two loops on two changes
- **WHEN** both have an open task
- **THEN** one coder turn runs, the other loop's `status` names the lanes, and its turn starts when the first turn ends

#### Scenario: a turn in progress {#coding-loop/FR-012/S3}
- **GIVEN** two coder turns running and `lanes:` set to 2
- **WHEN** a person lowers `lanes:` to 1
- **THEN** both turns and their checks complete, and the next turn starts only when one turn is left running

#### Scenario: a wait that runs out exits 75 {#coding-loop/FR-012/S4}
- **GIVEN** a loop waiting for a turn slot, another for a heavy-run slot and another for a gate check, each held past the bound by a controlled clock
- **WHEN** the bound runs out
- **THEN** each records one event naming what held it, keeps its branch, and exits 75; a wait released before the bound continues the loop

### Requirement: `coding-loop/FR-010` — an item for the person tells them

When an item addressed to the person (`coding-loop/FR-054`) opens, the
loop SHALL run the product's configured `on_wait` command with the run,
the task, the ask, the reason it is the person's and the path of any
change request as JSON on its standard input. An item addressed to the
orchestrator SHALL NOT run `on_wait`. A failing command SHALL be a run
event and SHALL NOT stop the loop. A product with no `on_wait` configured
SHALL record nothing for an item.

#### Scenario: a change request reaches the person {#coding-loop/FR-010/S1}
- **GIVEN** `on_wait` set to a command that keeps its input
- **WHEN** the coder of task 2.1 files a change request naming a requirement already archived under `openspec/specs/`
- **THEN** the command received the run, task 2.1, the ask, the archived requirement as the reason and the request's path, and task 2.2's run started

#### Scenario: a broken notifier does not stop the loop {#coding-loop/FR-010/S2}
- **GIVEN** `on_wait` set to a command that exits non-zero
- **WHEN** a change request naming a file outside its change opens an item for the person
- **THEN** the log holds the failure as a run event, and the next open task's run starts

#### Scenario: no notifier records nothing {#coding-loop/FR-010/S3}
- **GIVEN** no `on_wait` configured
- **WHEN** two items addressed to the person open
- **THEN** the log holds no event about a missing `on_wait`, and the next open task's run starts

## ADDED Requirements

### Requirement: `coding-loop/FR-262` - each loop runs in its own unit and outlives the watch

When `systemd-run` is on the path and the account's user manager answers, `mix lagrange.loop watch` SHALL start each loop as its own transient user service (`systemd-run --user --unit lagrange-loop-<run id>`) that runs the loop's command, and not as a process inside the watch. The unit SHALL start the loop again from its branch when it exits 75, at most three times. A loop SHALL count as live while its unit is active, so a stop or restart of the watch ends no loop and the next watch adopts the running ones. On a stop the watch SHALL start no new loop and exit once its tick ends. Without `systemd-run` the watch SHALL start each loop as it does today.

#### Scenario: a watch restart ends no loop {#coding-loop/FR-262/S1}
- **GIVEN** a fake `systemd-run` that records its arguments and starts the command as a separate process, and a watch that started a loop
- **WHEN** the watch is stopped and started again during the loop's turn
- **THEN** the loop's process runs on and finishes, the new watch marks no loop `orphaned`, and starts no second loop of the change

#### Scenario: an exit 75 starts the loop again from its branch {#coding-loop/FR-262/S2}
- **GIVEN** the unit a watch started, whose loop exits 75 after its first task's commit
- **WHEN** the unit starts it again
- **THEN** the new run starts from the loop's branch with the first task kept, and a fourth exit 75 starts nothing

#### Scenario: no systemd-run {#coding-loop/FR-262/S3}
- **GIVEN** no `systemd-run` on the path
- **WHEN** the watch starts a change
- **THEN** the loop runs as before, inside the watch

## REMOVED Requirements

### Requirement: `coding-loop/FR-239` - a base already proven skips the preflight finish gate

**Reason**: The preflight runs no finish gate on any base
(`coding-loop/FR-021`); in the seven days to 2026-11-10 its base proof
refused 25 of 51 loops as "base is red" and spent up to 8247 s per
start.

**Migration**: `Lagrange.Loop.Preflight` loses `proven/3`, `red_base/2`,
`record_pass/3` and `run_finish_gate/3`; their tests go with them. A
loop starts from `origin/green` (`coding-loop/FR-261`).

### Requirement: `coding-loop/FR-260` - one proof of a base commit per machine

**Reason**: Nothing on the start path proves a base, so nothing waits on
another prover (`coding-loop/FR-261`). The landing proves its merged tree
before the push (`coding-loop/FR-249`, `coding-loop/FR-032`).

**Migration**: `Lagrange.Loop.BaseProof`, `Preflight.shared/2`, the watch's
`BaseProof.prover` hold and the mirror's `lagrange-green-proving` file
are deleted with their tests. The watch holds no change for a prover.
