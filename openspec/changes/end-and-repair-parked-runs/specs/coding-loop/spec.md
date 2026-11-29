## ADDED Requirements

### Requirement: `coding-loop/FR-503` - a parked run ends by command

`mix lagrange.loop withdraw RUN` SHALL end the task run RUN (an id or a
prefix) when it is `waiting` or `stalled`: the run SHALL move to
`withdrawn` with the ask `withdrawn: REASON` (REASON from `--reason`, else
`withdrawn by NAME`), its open inbox item SHALL close, and a `withdrawn`
event SHALL record the reason, the person or `orchestrator` (`--by`) and
the surface. `--change CHANGE` SHALL do the same for every parked run of
CHANGE, and `--task T` SHALL narrow it to one task. The run's branch, its
kept ref and its worktree SHALL stay; gc's own rules remove them later.
The task SHALL stay open in `tasks.md`. A run withdrawn by this command
SHALL make its change startable as `coding-loop/FR-505` states for an
expiry, unless `--hold` is given, which SHALL place the `change:CHANGE`
hold that `resume --change CHANGE` lifts.

A repeat on a run already withdrawn SHALL print `run ID: already
withdrawn` and exit 0. A run in any other state SHALL be refused with its
state named and exit 1, and SHALL change nothing; with `--change`, a
refused run SHALL be named and SHALL NOT stop the others. The orchestrator
SHALL NOT withdraw a run whose ask is addressed to the person.

#### Scenario: a waiting run is withdrawn {#coding-loop/FR-503/S1}
- **GIVEN** a run R of change C task 2.1 in state `waiting` with an open inbox item and a kept ref
- **WHEN** `mix lagrange.loop withdraw R --reason "task rewritten"` runs
- **THEN** R is `withdrawn` with the ask `withdrawn: task rewritten`, the item is closed, one `withdrawn` event names the reason and the person, the kept ref and the branch remain, and the command exits 0

#### Scenario: a stalled run and a repeat {#coding-loop/FR-503/S2}
- **GIVEN** a run R in state `stalled`
- **WHEN** `withdraw R` runs twice
- **THEN** R is `withdrawn` after the first, the second prints `already withdrawn`, and both exit 0

#### Scenario: a converged run is refused {#coding-loop/FR-503/S3}
- **GIVEN** change C with one `waiting` run and one `converged` run, both of task 2.1
- **WHEN** `withdraw --change C` runs and then `withdraw` names the converged run
- **THEN** the waiting run is `withdrawn`, the second command names the state `converged`, exits 1 and changes nothing

#### Scenario: the orchestrator and a person's ask {#coding-loop/FR-503/S4}
- **GIVEN** a waiting run whose ask is addressed to the person
- **WHEN** `withdraw R --by orchestrator` runs
- **THEN** it exits 1 naming the person as the addressee and R is still `waiting`

### Requirement: `coding-loop/FR-504` - a parked run of a closed task or a gone change is withdrawn

At each watch tick and on `mix lagrange.loop status` and `mix lagrange.loop
inbox`, where `coding-loop/FR-248` withdraws runs, the loop SHALL also
withdraw each `waiting` or `stalled` run whose task the base's `tasks.md`
marks done, with the reason `task done on BASE`, each one whose task the
base's `tasks.md` marks `{operator: ...}`, with the reason `operator task`,
and each one whose change
directory the base no longer holds, with the reason `change archived` when
the archive holds it and `change gone` otherwise. The withdrawal SHALL be
the one of `coding-loop/FR-503`, recorded `by: loop`. A run whose task is
still open SHALL stay parked.

#### Scenario: a ticked task {#coding-loop/FR-504/S1}
- **GIVEN** a waiting run of change C task 2.1, and the base's `tasks.md` of C with 2.1 ticked
- **WHEN** the watch ticks
- **THEN** the run is `withdrawn` with the reason `task done on main` and leaves the inbox, and a second tick withdraws nothing

#### Scenario: an archived change {#coding-loop/FR-504/S2}
- **GIVEN** a stalled run of change C, and a base where C is under `openspec/changes/archive/`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** the run is `withdrawn` with the reason `change archived` and `status` lists it as withdrawn

#### Scenario: an open task stays {#coding-loop/FR-504/S3}
- **GIVEN** a waiting run of an open task of a change the base holds
- **WHEN** the watch ticks
- **THEN** the run is still `waiting`

#### Scenario: an operator task {#coding-loop/FR-504/S4}
- **GIVEN** a waiting run of change C task 2.1, and the base's `tasks.md` of C with 2.1 open and marked `{operator: run the converge}`
- **WHEN** the watch ticks
- **THEN** the run is `withdrawn` with the reason `operator task` and leaves the inbox, and a second tick withdraws nothing

### Requirement: `coding-loop/FR-505` - a parked run expires and its change starts again once

The watch SHALL withdraw each `waiting` or `stalled` run whose park is
older than `loop: [parked_ttl_days:]` (default 3) and whose change has no
live loop, with the reason `expired after N days`. The age SHALL count
from the time the run last parked or stalled, so a run raised again
counts from its newest ask. Once a change has no parked run left, the
watch SHALL treat a change whose newest loop holds a run withdrawn by
expiry or by `coding-loop/FR-503` as startable, once per change, task and
ask shape as `coding-loop/FR-313` folds asks, starting it from that run's
branch when the branch exists and from the base otherwise, within its
usual limits, locks, claims and holds. A second expiry or command
withdrawal of the same change, task and ask shape SHALL NOT start the
change again; it SHALL open one inbox item addressed to the person naming
the change, the task, both runs, the ask's first line and `mix
lagrange.loop run CHANGE --from RUN`. `parked_ttl_days: 0` SHALL turn
expiry off.

#### Scenario: an old waiting run {#coding-loop/FR-505/S1}
- **GIVEN** `parked_ttl_days: 3`, a waiting run R of change C parked 4 days ago, no live loop of C, and R's branch
- **WHEN** the watch ticks twice
- **THEN** R is `withdrawn` with the reason `expired after 4 days`, one loop of C starts from R's branch, and the second tick starts no other loop of C

#### Scenario: a young run and a live loop {#coding-loop/FR-505/S2}
- **GIVEN** a waiting run parked 2 days ago, and a waiting run parked 5 days ago whose change has a live loop
- **WHEN** the watch ticks
- **THEN** both are still `waiting`

#### Scenario: the same ask expires twice {#coding-loop/FR-505/S3}
- **GIVEN** change C whose first run on task 2.1 expired, whose restarted run parked on an ask of the same shape, and that run 4 days old
- **WHEN** the watch ticks
- **THEN** the second run is `withdrawn`, no loop of C starts, and one item for the person names C, 2.1, both runs and the run command

#### Scenario: expiry off {#coding-loop/FR-505/S4}
- **GIVEN** `parked_ttl_days: 0` and a run parked 30 days ago
- **WHEN** the watch ticks
- **THEN** the run is still parked

### Requirement: `coding-loop/FR-506` - one parked run per change and task

The store SHALL hold at most one `waiting` or `stalled` run per repository,
change and task. When a run parks or stalls on a task that already has a
parked run, the older one SHALL be withdrawn with the reason `superseded
by RUN` in the same transaction, and its open inbox item SHALL fold into
the newer run's item. When a run converges on a task, every parked run of
that change and task SHALL be withdrawn with the reason `superseded by
RUN`. At the first watch tick after the store gains this rule, each
group of parked runs of one change and task SHALL keep only its newest,
withdrawing the rest the same way.

#### Scenario: a newer park supersedes {#coding-loop/FR-506/S1}
- **GIVEN** a waiting run R1 of change C task 2.1
- **WHEN** a run R2 of C task 2.1 parks
- **THEN** R1 is `withdrawn` with the reason `superseded by R2`, R2 is `waiting`, and the inbox holds one item for C 2.1

#### Scenario: a converged retry supersedes a stall {#coding-loop/FR-506/S2}
- **GIVEN** a stalled run R1 of change C task 2.1
- **WHEN** a retry run R2 of C task 2.1 converges
- **THEN** R1 is `withdrawn` with the reason `superseded by R2`

#### Scenario: the store refuses a second parked run {#coding-loop/FR-506/S3}
- **GIVEN** a waiting run of change C task 2.1
- **WHEN** a second run of C task 2.1 is moved to `waiting` without the supersede step
- **THEN** the write is refused and the first run is unchanged

#### Scenario: duplicates left from before {#coding-loop/FR-506/S4}
- **GIVEN** three waiting runs of change C task 2.1 written before the rule, the newest R3
- **WHEN** the watch ticks
- **THEN** R3 is `waiting` and the two others are `withdrawn` with the reason `superseded by R3`

### Requirement: `coding-loop/FR-507` - a decision whose effect died is not stuck

When the reaper of `coding-loop/FR-381` returns a run to `waiting` because
the process taking its decision's effect is gone, the decision SHALL
either be delivered again by the loop or be cleared, with its item
reopened and the `reaped` event naming the cleared answer; a run SHALL
NOT be left waiting with a decision that no process is taking and none
will deliver. While a run waits with no live effect for its decision, a
repeat of that answer SHALL take effect and SHALL NOT print `already
applied`.

`mix lagrange.loop undecide TARGET [--by orchestrator]` SHALL clear the
decision on TARGET, a waiting run's ask or an open inbox item, and record
an `undecided` event naming who cleared it and the answer cleared. It
SHALL be refused, naming the process, while a live process takes that
decision's effect; refused on a closed item; and refused to the
orchestrator on an item addressed to the person. On a target with no
decision it SHALL print `nothing to clear` and exit 0.

#### Scenario: a repeat after a killed answer {#coding-loop/FR-507/S1}
- **GIVEN** a waiting run R answered `continue`, whose answer process was killed after the decision was recorded, and the reaper's pass
- **WHEN** the same person answers R `continue` again
- **THEN** the answer takes effect, R leaves `waiting`, and the output does not contain `already applied`

#### Scenario: undecide by hand {#coding-loop/FR-507/S2}
- **GIVEN** a waiting run R whose ask carries the decision `split` and no live process for it
- **WHEN** `mix lagrange.loop undecide R` runs and R is then answered `continue`
- **THEN** one `undecided` event names `split` and the person, and `continue` takes effect

#### Scenario: undecide while the effect runs {#coding-loop/FR-507/S3}
- **GIVEN** a run whose decision's effect runs in a live process P
- **WHEN** `undecide` names the run
- **THEN** it exits 1 naming P and the decision stays

### Requirement: `coding-loop/FR-508` - a restored diff is not left in the worktree

When a run ends in any state other than `converged` or `waiting` with a
kept ref, the runner SHALL write the uncommitted changes of its worktree,
untracked files included, as a commit on
`refs/loop-attic/<branch>/<run>` and reset the worktree to its head,
before it records the run's end. Before an answer or a delivery restores a
kept diff, merges the base, or starts a turn in a loop's worktree, it
SHALL check the worktree: changes with no live run on that worktree SHALL
be written the same way under the run that left them, or under `orphan`
when none is known, named in the run log and in the answer's output, and
the step SHALL then go on. When another run of the loop is live in that
worktree, the answer SHALL NOT touch it, SHALL leave the decision
recorded, and SHALL name the live run.

#### Scenario: a faulted run after a restore {#coding-loop/FR-508/S1}
- **GIVEN** a loop worktree where run R1's kept diff was restored, and R1 then ends `failed`
- **WHEN** run R2 of the same loop is answered
- **THEN** `refs/loop-attic/<branch>/R1` holds R1's changes, R2's restore and turn proceed without "local changes would be overwritten", and the answer's output names the attic ref

#### Scenario: leftovers of a killed process {#coding-loop/FR-508/S2}
- **GIVEN** a loop worktree with one modified and one untracked file and no live run on it
- **WHEN** a run of that loop is answered
- **THEN** both files are in a commit under `refs/loop-attic/`, the worktree is clean before the restore, and the run log names the ref

#### Scenario: a live run in the worktree {#coding-loop/FR-508/S3}
- **GIVEN** run R1 live in a loop's worktree and a waiting run R2 of the same loop
- **WHEN** R2 is answered
- **THEN** the worktree is untouched, R2 stays `waiting` with its decision recorded, and the output names R1

### Requirement: `coding-loop/FR-509` - loop commands in one checkout do not stand on the build lock

Several `mix lagrange.loop` commands started at once in one checkout
SHALL all finish. No `mix lagrange.loop` command SHALL hold the build
lock while its own command runs, nor while it waits on a process that
needs the same lock. A `mix lagrange.loop` command SHALL NOT compile the
project it runs in. `status` SHALL read the change claims of the
claims remote with one listing and one fetch, whatever their number. A
command that does wait on the lock SHALL print, within 10 seconds and
then every 60 seconds, the pid and command line of the process holding
it, and SHALL take the lock once that process is gone.

#### Scenario: four commands at once on a current build {#coding-loop/FR-509/S1}
- **GIVEN** a fixture checkout whose build is current and whose claims remote holds 30 claims and answers each fetch slowly
- **WHEN** `status`, `inbox`, `log` and an `answer` with a stub effect start at once in it
- **THEN** all four exit within 60 seconds and none of them holds the build lock while its command runs

#### Scenario: a stale build {#coding-loop/FR-509/S2}
- **GIVEN** the fixture checkout with one source file touched
- **WHEN** `status` and `inbox` start at once
- **THEN** neither compiles the project's sources, and both exit 0

#### Scenario: a holder that does not move {#coding-loop/FR-509/S3}
- **GIVEN** a process holding the checkout's build lock and idle
- **WHEN** `mix lagrange.loop status` needs the lock
- **THEN** within 10 seconds its output names the holder's pid and command line
