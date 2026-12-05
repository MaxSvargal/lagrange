## ADDED Requirements

### Requirement: `coding-loop/FR-606` - a refused commit parks the run with the hook's reason

When the repository's hook refuses a commit the runner makes in a run's
worktree (a task, plan, repair, stable-part or revert commit), the runner
SHALL keep the worktree's tree under the run's ref, leave the worktree
clean, and park the run with an ask that names the commit, the last lines of
the hook's output with its compile lines (`==>`, `Compiling`,
`Generated`, `warning:` blocks) left out, and the answers `subject: TEXT` and a fix in
words, without raising, so its process ends with the waiting code of
`coding-loop/FR-236`. An
answer `subject: TEXT` SHALL restore the kept tree and, when the answer
brought no base commit into the branch, SHALL commit it with TEXT as the
subject and close the task with no coder turn and no check. Any other
answer, or `subject: TEXT` after the base moved, SHALL restore the kept
tree and start the coder's turn with the answer and the hook's reason,
followed by the check and the commit. A commit refused again SHALL park
the run again with the new reason.

#### Scenario: a refused task commit parks the run {#coding-loop/FR-606/S1}
- **GIVEN** a repository whose commit-msg hook refuses every message holding `XFAIL`, a task `1.1` whose closing note's subject is `XFAIL subject`, and a stub agent that converges with a passing check
- **WHEN** the loop runs the change
- **THEN** the loop ends `waiting` with its exit code 10 (`coding-loop/FR-236`), not a crash, the run is `waiting` with an ask holding the hook's refusal line and `subject:`, its ref's tree holds the ticked `tasks.md` and the task's edits, the worktree is clean, and the branch has no commit for `1.1`

#### Scenario: a subject answer commits the kept tree without a turn {#coding-loop/FR-606/S2}
- **GIVEN** the waiting run of S1 and a base that has not moved
- **WHEN** a person runs `mix lagrange.loop answer RUN "subject: Add the stock check"`
- **THEN** the branch's new commit has the subject `Add the stock check` and the kept tree, the task is closed, and the stub agent received no turn and the check did not run

#### Scenario: another answer resumes the coder with the reason {#coding-loop/FR-606/S3}
- **GIVEN** the waiting run of S1
- **WHEN** a person answers `use an English subject`
- **THEN** the coder's turn prompt holds the answer and the hook's refusal line, and after it the check runs and the task is committed

#### Scenario: a refused plan commit parks too {#coding-loop/FR-606/S4}
- **GIVEN** a repository whose commit-msg hook refuses every commit, and a plan run whose stub agent writes `tasks.md`
- **WHEN** the plan run closes
- **THEN** the run is `waiting` with an ask naming the plan commit and the hook's output, and no error is raised

### Requirement: `coding-loop/FR-607` - the loop drops a subject outside ASCII

When the loop commits a task, the subject SHALL be the first of the
task's `{subject:}` marker and the closing note's `subject` (`coding-loop/FR-237`)
whose every character is printable ASCII (U+0020 to U+007E), and
otherwise the change's title followed by the task id as
`coding-loop/FR-237` defines them. The task's `closed` event SHALL record
each subject dropped. A subject given to `mix
gatehouse.openspec.task_commit --subject` SHALL be used as given.

#### Scenario: a note subject outside ASCII falls back to the title {#coding-loop/FR-607/S1}
- **GIVEN** a change `add-stock-check` whose task `2.1` has no marker, and a closing note whose `subject` is `Vérifier le stock`
- **WHEN** the loop commits task `2.1`
- **THEN** the commit's subject is `Add stock check 2.1`, and the `closed` event records the dropped subject

#### Scenario: an ASCII note subject is kept after a dropped marker {#coding-loop/FR-607/S2}
- **GIVEN** a task whose marker is `{subject: Vérifier}` and a closing note whose `subject` is `Check the stock`
- **WHEN** the loop commits the task
- **THEN** the commit's subject is `Check the stock`

#### Scenario: a lane's subject is not filtered {#coding-loop/FR-607/S3}
- **GIVEN** a repository with no commit-msg hook and a ticked task `2.1`
- **WHEN** `mix gatehouse.openspec.task_commit CHANGE 2.1 --subject "Café menu"` runs
- **THEN** the commit's subject is `Café menu`

### Requirement: `coding-loop/FR-608` - `rehearse --stale` rehearses every missing record

In the workspace, `mix lagrange.loop rehearse --stale` SHALL select,
besides the changes of `coding-loop/FR-389`, every open change that is
not a draft and has no `rehearsal.txt`, whatever base the command
resolves and whether or not the diff against it changes the loop's
accounting.

#### Scenario: a missing record with no accounting diff {#coding-loop/FR-608/S1}
- **GIVEN** a checkout at its base's commit, an approved open change with no `rehearsal.txt`, a draft with none, and an approved change whose record names this lib tree
- **WHEN** the workspace's selector for `rehearse --stale` runs
- **THEN** it selects the approved change with no record and neither of the others

#### Scenario: a base that cannot be resolved {#coding-loop/FR-608/S2}
- **GIVEN** a checkout whose base names no commit, and an approved open change with no `rehearsal.txt`
- **WHEN** the workspace's selector for `rehearse --stale` runs
- **THEN** it selects that change

### Requirement: `coding-loop/FR-609` - `resume --change` hands a failed or stalled change back to the watch

`mix lagrange.loop resume --change NAME [--by orchestrator]` SHALL, besides
lifting the hold of `coding-loop/FR-436`, hand NAME back to the watch when
it has no live loop or plan run and its newest finished code loop ended
`failed` or `stalled`: it SHALL record a `handed_back` event on that loop
with the `--by`, and the watch SHALL then count that loop as stopped for
`coding-loop/FR-015`, starting NAME again from that loop's branch within
its usual limits, locks, holds and claims, in its own unit. The command
SHALL print which loop it handed back, or that there was none and why
(a live loop, a newest loop that ended otherwise, or no loop). A hand-back
SHALL count for one start only: a loop that ends `failed` or `stalled`
after it needs another `resume --change`.

#### Scenario: a failed change starts again from its branch {#coding-loop/FR-609/S1}
- **GIVEN** an approved change C whose only code loop ended `failed` with class `change` and whose branch holds a commit for task `1.1`
- **WHEN** `mix lagrange.loop resume --change C --by orchestrator` runs and the watch ticks
- **THEN** the command names the loop it handed back, a `handed_back` event records `by` `orchestrator`, and the watch starts a new loop of C from that branch in a unit

#### Scenario: a stalled change behind earlier loops {#coding-loop/FR-609/S2}
- **GIVEN** a change D with one converged loop and a newer loop that ended `stalled`, on a base that has not moved
- **WHEN** `resume --change D` runs and the watch ticks twice
- **THEN** the first tick starts D from the stalled loop's branch and the second starts nothing more for D

#### Scenario: nothing to hand back {#coding-loop/FR-609/S3}
- **GIVEN** a change E with a live loop, and a change F whose newest loop converged
- **WHEN** `resume --change E` and `resume --change F` run
- **THEN** each exits 0 saying why nothing was handed back, no `handed_back` event exists, and the watch starts neither

#### Scenario: one hand-back, one start {#coding-loop/FR-609/S4}
- **GIVEN** the change C of S1 after its new loop also ended `failed`
- **WHEN** the watch ticks
- **THEN** it does not start C, and its wait line names `resume --change C`

## MODIFIED Requirements

### Requirement: `coding-loop/FR-324` - a crash has a class, platform or change

`Watch.guarded/5` SHALL record, with the `crashed` event and on the loop,
a `class`. The class SHALL be `platform` when the exception is an
`UndefinedFunctionError`, a `FunctionClauseError`, a `KeyError` or a
`:badfun` error whose first stacktrace frame is a module of the Lagrange packages, when the run's
process ended with reason `:killed`, when the loop's unit ended with
result `oom-kill` or `signal` (`coding-loop/FR-273`), or when the
exception or exit reason is `:enospc` or its message holds `no space
left on device` in any case. Every other exception SHALL be class
`change`. A crash of class `change` SHALL end the loop `failed` and the
change SHALL stay finished for the watch until `resume --change` hands
it back (`coding-loop/FR-609`).

#### Scenario: an undefined loop function is a platform crash {#coding-loop/FR-324/S1}
- **GIVEN** a run that raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: any other exception is a crash on merits {#coding-loop/FR-324/S2}
- **GIVEN** a run that raises `RuntimeError` "boom"
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the class is `change`, the loop is `failed`, and the next tick says the watch does not start the change again

#### Scenario: a missing key in a loop module is a platform crash {#coding-loop/FR-324/S3}
- **GIVEN** a run that raises `KeyError` for key `:proofs` with first frame `Lagrange.Loop.Preflight.shared/2`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: a full disk is a platform crash {#coding-loop/FR-324/S4}
- **GIVEN** one run that raises `File.Error` with reason `:enospc`, and another that raises a `RuntimeError` whose message holds `fatal: write error: No space left on device`
- **WHEN** `Watch.guarded/5` rescues each
- **THEN** both `crashed` events and both loops carry class `platform`

### Requirement: `coding-loop/FR-241` - several orchestrators drive one product loop and dispatch nothing twice

A product SHALL have one loop per host that runs it, and that loop's
watch SHALL be the only dispatcher of the product's approved changes
(`coding-loop/FR-015`). People and agent sessions, on the loop host or
elsewhere, SHALL drive it through its commands and its MCP server, which
decide against the loop's database one at a time (`coding-loop/FR-014`);
an operator's request SHALL enter as a draft or an approval on the base
branch, or as a loop command, never as an edit in the loop's checkout. A
change SHALL be claimed on the shared remote that holds the requirement
id claims (`verification/FR-1158`) as the ref `refs/claims/<change>`,
pushed without force, so that a second claimant's push is rejected. The
watch SHALL claim a change before it starts the change's loop or its
plan run, SHALL start neither for a change whose claim it does not hold,
naming the holder in `status`, and SHALL delete its own claim when the
change has no running loop or plan run. A claim older than one hour
whose holder is on this host and is gone (a loop claim whose checkout no
longer exists or whose watch, the process the claim names, no longer
runs; a lane claim whose checkout or branch no longer exists) SHALL
count as no claim, and a claimant SHALL replace it only if the ref still
names the claim it read; when the remote refuses the replacement, the
claimant SHALL take the claim as held by its holder and SHALL NOT try
again in that call. A claim whose holder is elsewhere
SHALL never count as gone.
`mix lagrange.loop claim CHANGE` and `mix lagrange.loop release CHANGE`
SHALL take and drop a claim for the lane checked out where they run,
`claim` refusing with the holder's name when another holds it, and
`release --force CHANGE` SHALL drop the claim whoever holds it, naming
the holder it dropped. `claim` and a plain `release` SHALL refuse,
taking or dropping nothing, when the checkout's `HEAD` names no branch;
`release --force` SHALL need no branch and SHALL work from a detached
`HEAD`. When the remote does not
answer, `claim` and `release` SHALL say `no claim taken: remote did not
answer` (or `no claim dropped`) and exit non-zero, while the watch SHALL
go on starting changes as it does without claims.
`mix gatehouse.lane.new NAME --change CHANGE` SHALL claim CHANGE for
`lane/NAME` before it creates the worktree, and SHALL create nothing
when the claim is taken or the remote does not answer, saying which;
when the worktree then cannot be added, it SHALL drop the claim it took.
Each run branch SHALL have one writer, its run's
worktree, and the base SHALL move only through the lander
(`coding-loop/FR-155`).

#### Scenario: a lane's claim keeps the loop off a change {#coding-loop/FR-241/S1}
- **GIVEN** an approved change C that a lane claimed with `mix lagrange.loop claim C`
- **WHEN** the watch ticks
- **THEN** it starts no loop for C, and `status` says C waits on the claim and names its holder

#### Scenario: the loop claims what it starts {#coding-loop/FR-241/S2}
- **GIVEN** an approved change C with no claim
- **WHEN** the watch starts C's loop, and a lane then runs `mix lagrange.loop claim C`
- **THEN** `refs/claims/C` exists on the shared remote before the loop's first turn, and the lane's claim is refused naming the loop as the holder

#### Scenario: a claim ends with its loop {#coding-loop/FR-241/S3}
- **GIVEN** the watch holds the claim on C
- **WHEN** C's loop ends and the watch ticks again
- **THEN** `refs/claims/C` no longer exists on the shared remote

#### Scenario: a plan run honours a claim {#coding-loop/FR-241/S4}
- **GIVEN** an approved change C with tasks to plan, claimed by a lane
- **WHEN** the watch ticks
- **THEN** it starts no plan run for C and `status` names the holder; once the lane releases C, the next tick claims C and starts the plan run

#### Scenario: a claim whose holder is gone, and a forced release {#coding-loop/FR-241/S5}
- **GIVEN** a claim on C made two hours ago by a lane on this host whose branch has since been deleted, a claim on D held by a lane on another host, and a claim on E held by a lane on another host
- **WHEN** a second lane runs `mix lagrange.loop claim C` and `mix lagrange.loop claim D`, then `mix lagrange.loop release --force D`, and a checkout with a detached `HEAD` runs `mix lagrange.loop release E` and then `mix lagrange.loop release --force E`
- **THEN** C is claimed by the second lane, D is refused naming the other host, the forced release drops D naming its former holder, the plain release of E is refused naming the detached `HEAD` and drops nothing, and the forced release of E drops it naming its former holder

#### Scenario: a remote that does not answer, and a detached HEAD {#coding-loop/FR-241/S6}
- **GIVEN** a checkout whose claims remote does not answer, and a second checkout with a detached `HEAD`
- **WHEN** `mix lagrange.loop claim C` runs in each
- **THEN** the first prints `no claim taken: remote did not answer` and exits non-zero, the second refuses naming the detached `HEAD`, and the remote holds no claim from either

#### Scenario: a lane created for a change claims it {#coding-loop/FR-241/S7}
- **GIVEN** a remote holding the claim on D by another branch, and no claim on C
- **WHEN** `mix gatehouse.lane.new a --change C` and `mix gatehouse.lane.new b --change D` run
- **THEN** `lane/a` exists and holds the claim on C, and `lane/b` is refused naming D's holder and no worktree or branch for it exists; `mix gatehouse.lane.new c --change E --base nothing` fails and leaves no claim on E

#### Scenario: a loop claim whose watch has ended {#coding-loop/FR-241/S8}
- **GIVEN** a claim on C made two hours ago on this host by the watch of a checkout that still exists, whose process has ended, and a claim on D made as long ago by a watch that still runs
- **WHEN** a lane runs `mix lagrange.loop claim C` and `mix lagrange.loop claim D`
- **THEN** C is claimed by the lane, and D is refused naming the watch

#### Scenario: a replacement the remote refuses {#coding-loop/FR-241/S9}
- **GIVEN** a claim on C that has lapsed, on a remote that refuses every update of an existing claim
- **WHEN** a lane claims C
- **THEN** the claim returns once, refused naming the lapsed holder, and the remote still holds that claim

