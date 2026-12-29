# loop-resources Specification

## Purpose
What a loop process holds on its machine: turn limits, database connections, processes, gate logs and worktrees.

## Requirements

### Requirement: `coding-loop/FR-263` - a gate run keeps its whole output in a file outside the worktree

Every gate run the loop starts (a task gate, the finish gate, a plan
run's gate, the preflight's proof of the base) SHALL write the whole
output of the gate command, standard output and standard error, to a file
under the `gates` directory of the host profile's `root`, named by the
run or loop, the gate and the first seven characters of the commit it
graded, and SHALL return the file's path as `log` in the check. A second
run of the same name SHALL NOT overwrite the first. Removing the run's
worktree SHALL NOT remove the file. A log that cannot be written SHALL
NOT fail the check; its `log` is nil.

#### Scenario: a failed gate's output outlives its worktree {#coding-loop/FR-263/S1}
- **GIVEN** a gate command that prints a line `boom: the real reason` on standard error and exits 1 in a scratch worktree
- **WHEN** the loop runs the gate and then removes the worktree
- **THEN** the check's `log` names a file outside the worktree that holds `boom: the real reason`, and the file still exists

#### Scenario: a repeat run keeps the first log {#coding-loop/FR-263/S2}
- **WHEN** the loop runs the same gate on the same commit twice
- **THEN** two files exist and each holds its own run's output

### Requirement: `coding-loop/FR-264` - a message that cites a failed gate names its log and, without a finding, shows the output's tail

Every refusal, park, hand-back finding and run event that cites a failed
gate SHALL name the gate's log path. When the gate failed and no finding
parsed from its output, the message SHALL carry the last 20 lines of the
output in place of a bare "failed".

#### Scenario: a base proof that parsed nothing says why {#coding-loop/FR-264/S1}
- **GIVEN** a finish gate on the base that exits 1 and prints 30 lines, the last of which is `mix: cannot compile`, with no `--json` step line
- **WHEN** the preflight refuses the start because the base is red
- **THEN** the refusal names the log path and carries the last 20 of those lines, `mix: cannot compile` among them, and not the first 10

#### Scenario: a park for a red task gate names the log {#coding-loop/FR-264/S2}
- **GIVEN** a task gate that fails with parsed findings and the coder cannot fix them within its attempts
- **WHEN** the runner parks the task
- **THEN** the park's reason names the gate's log path

### Requirement: `coding-loop/FR-265` - each gate run is one run event

Each gate run SHALL record one run event `gate_run` with the gate, the
exit status, the duration in milliseconds and the log path, whether it
passed or not, so that `mix lagrange.loop log` prints it among the loop's
steps.

#### Scenario: the log shows the gate trace {#coding-loop/FR-265/S1}
- **GIVEN** a loop whose task gate failed once and passed on the second run
- **WHEN** a person runs `mix lagrange.loop log`
- **THEN** it prints two `gate_run` lines in order, the first with a non-zero `exit`, the second with `exit=0`, each with `gate`, `duration_ms` and `log`

### Requirement: `coding-loop/FR-259` - a loop session loads no MCP server

Every coder and reviewer turn SHALL start the agent CLI with
`--strict-mcp-config` and no `--mcp-config`, so that no MCP server from
the repository, the user or a plugin loads into the session.

#### Scenario: a turn's argv carries --strict-mcp-config {#coding-loop/FR-259/S1}
- **GIVEN** a turn request for any role
- **WHEN** the loop builds the agent CLI's argv
- **THEN** the argv contains `--strict-mcp-config` and does not contain `--mcp-config`

### Requirement: `coding-loop/FR-321` - the turn limit follows memory and counts the whole host

When no turn limit is set, the default limit SHALL be the smaller of the
online cores and the memory runs may hold divided by `run_memory` of the host
profile (default 2 GB), and at least 1. The memory runs may hold SHALL be the
`MemoryMax` of `lagrange-runs.slice` when the user manager gives one in bytes,
else the host's total memory. The runs in flight SHALL be counted over every
loop run unit of the owner on the host, so two watches share one limit.

#### Scenario: memory binds {#coding-loop/FR-321/S1}
- **GIVEN** 16 cores, 32 GB and `run_memory` 4 GB with no limit set
- **WHEN** the default limit is read
- **THEN** it is 8

#### Scenario: two watches share the limit {#coding-loop/FR-321/S2}
- **GIVEN** a limit of 4 and 3 live run units of another watch's repository
- **WHEN** this watch ticks with room for many starts
- **THEN** it starts one run

#### Scenario: the run slice binds {#coding-loop/FR-321/S3}
- **GIVEN** 16 cores, 32 GB, a `lagrange-runs.slice` `MemoryMax` of 14 GB and the default `run_memory`, with no limit set
- **WHEN** the default limit is read
- **THEN** it is 7

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

When a watch finds its own unit or a run unit ended by the OOM killer, it
SHALL record one `oom_killed` event per kill and keep one open inbox item for
the orchestrator per slice for the kills at most two minutes apart, naming the
slice, the peak and the limit of its memory, and the units.
`Status.health_metrics/3` SHALL count these events per day, and a day with one
SHALL NOT read `unattended`.

#### Scenario: a kill shows in the metrics {#coding-loop/FR-322/S1}
- **GIVEN** a run unit whose result is `oom-kill`
- **WHEN** the watch ticks and `metrics --days 1` runs
- **THEN** one open inbox item names the unit and the day counts 1 `oom_killed` and is not `unattended`

#### Scenario: the watch's own kill is recorded once {#coding-loop/FR-322/S2}
- **GIVEN** the journal of the watch's own unit records that it failed with result `oom-kill`
- **WHEN** the restarted watch ticks twice
- **THEN** there is one `oom_killed` event and one open inbox item naming the watch's unit

#### Scenario: the kills of one overrun are one item {#coding-loop/FR-322/S3}
- **GIVEN** two run units of one slice that the OOM killer ended within two minutes
- **WHEN** the watch ticks
- **THEN** there are two `oom_killed` events and one open item naming the slice, its peak, its limit and both units

### Requirement: `coding-loop/FR-387` - a loop process holds the few loop-database connections its role needs

A loop process SHALL start the loop database's repository with a pool
sized for its role, whatever pool the repository's library defaults
to: two connections for a loop run, four for the watch and two for
any other `mix lagrange.loop` command.

#### Scenario: a loop run holds two connections {#coding-loop/FR-387/S1}
- **GIVEN** a `mix lagrange.loop run <change> --loop <id>` process
- **WHEN** six of its queries wait on the loop database at once
- **THEN** two backends answer them, and the cluster lists two sessions under its name

#### Scenario: the watch holds four and a one-off command two {#coding-loop/FR-387/S2}
- **GIVEN** a `mix lagrange.loop watch` process and a `mix lagrange.loop status` process
- **WHEN** six queries of each wait on the loop database at once
- **THEN** four backends answer the watch's and two the command's

### Requirement: `coding-loop/FR-388` - a loop process names itself to the database

Every session a loop process opens on the loop database SHALL carry
an `application_name` that names its holder:
`lagrange-loop:run:<loop>:<first change>` for a run,
`lagrange-loop:watch:<repository>` for the watch and
`lagrange-loop:<command>:<repository>` for any other command, cut to
the 63 bytes PostgreSQL keeps.

#### Scenario: each holder is named {#coding-loop/FR-388/S1}
- **GIVEN** a run of loop `04748f36` on changes `close-the-gap` and `and-another`, the watch and `mix lagrange.loop gc`, in a checkout named `<repository>`
- **WHEN** each reads its own `application_name`
- **THEN** they read `lagrange-loop:run:04748f36:close-the-gap`, `lagrange-loop:watch:<repository>` and `lagrange-loop:gc:<repository>`, and a run on a change name too long for 63 bytes reads the first 63 bytes of its name and still connects

### Requirement: `coding-loop/FR-374` - gc and the orphan rule keep a parked run's worktree

`mix lagrange.loop gc` SHALL count a loop as parked when any of its task
runs is in state `waiting` or `stalled`, whatever the loop's outcome,
and SHALL keep that loop's branches and kept refs, listing it as
`parked` with the task run and the first line of its ask. It SHALL keep
a parked loop's plain worktree; a parked loop's slot of a pool SHALL be
returned as `coding-loop/FR-587` states, after its changes are kept. When
the watch finds a loop's owner gone (`orphaned`), it SHALL leave that
loop's `waiting` and `stalled` task runs in their state.

#### Scenario: an orphaned loop with a waiting run {#coding-loop/FR-374/S1}
- **GIVEN** a loop whose outcome is `failed` after an `orphaned` event, one task run of it in state `waiting` with an ask, its plain worktree and its branch
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch remain, the output lists the loop as parked with the run and the ask's first line, and the task run is still `waiting`

#### Scenario: an ended loop with no parked run {#coding-loop/FR-374/S2}
- **GIVEN** a loop whose outcome is `failed` and whose task runs are all `converged` or `failed`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** its worktree and its branches are gone

#### Scenario: the orphan rule leaves a waiting run {#coding-loop/FR-374/S3}
- **GIVEN** a running loop whose owner process is gone and whose task runs are one `waiting` and one `running`
- **WHEN** the watch ticks
- **THEN** the loop ends `failed` with an `orphaned` event, the waiting run is still `waiting` with its ask, and the loop's worktree remains

#### Scenario: a parked loop in a slot {#coding-loop/FR-374/S4}
- **GIVEN** a loop whose outcome is `waiting`, one task run of it `waiting` with an ask, in a slot of a pool with one uncommitted file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the output lists the loop as parked with the run and the ask's first line, the kept ref holds the file, the branch remains, and the slot is free

### Requirement: `coding-loop/FR-375` - an answer re-creates a missing worktree

When `mix lagrange.loop answer RUN TEXT` finds no directory at the
loop's recorded worktree, it SHALL add the worktree at that path from
the run's branch; when the branch is gone, on a branch of the run's
branch name at the parent of the run's kept ref, the head the run parked
on, so the kept diff goes back on top as before; and when both are gone, from the
loop's base on a branch of that name, telling the coder in the answer's
prompt that the run's earlier work is gone. It SHALL record a
`worktree_restored` run event naming the source before the answer goes
on as before.

#### Scenario: the branch survives {#coding-loop/FR-375/S1}
- **GIVEN** a waiting run whose worktree directory was removed and whose branch holds one commit of its task
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the worktree exists at the recorded path on the run's branch, a `worktree_restored` event names the branch, and the answer's turn starts

#### Scenario: only the kept ref survives {#coding-loop/FR-375/S2}
- **GIVEN** a waiting run whose worktree and branch are gone and whose kept ref `refs/loop/<run>/<task>` exists
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the worktree exists on a branch of the run's branch name at the kept ref's parent, the kept diff is on the tree, the `worktree_restored` event names the ref, and the answer's turn starts

#### Scenario: nothing survives {#coding-loop/FR-375/S3}
- **GIVEN** a waiting run whose worktree, branch and kept ref are all gone
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the worktree exists on a branch of the run's branch name at the base's commit, the `worktree_restored` event names the base, and the answer's prompt says the earlier work is gone

### Requirement: `coding-loop/FR-381` - a run whose process is gone does not stay running

A task run in state `running` SHALL count as live only while the process
that runs it exists: the loop's owner while the loop has no outcome, or
the `answer` process that resumed it, whose OS pid its `answered` event
records. When the watch starts and on each tick, it SHALL return each
task run in state `running` that is not live to `waiting` with its ask
and kept ref when it has an ask, and to `failed` otherwise, recording a
`reaped` run event, and the reaped run SHALL be answerable again. When any step of `answer` fails after it resumed
the run, `answer` SHALL return the run to `waiting` with its ask and
kept ref, SHALL print one line naming the failed step, and SHALL exit 1
without raising.

#### Scenario: a ghost under an ended loop {#coding-loop/FR-381/S1}
- **GIVEN** a task run in state `running` with an ask and a kept ref, whose loop's outcome is `waiting`, and whose newest `answered` event names a pid that does not exist
- **WHEN** the watch ticks
- **THEN** the run is `waiting` with the same ask and ref, a `reaped` event names it, and `mix lagrange.loop answer` on it starts the answer's turn

#### Scenario: a live answer is left alone {#coding-loop/FR-381/S2}
- **GIVEN** the run of S1 whose `answered` event names the pid of a live process
- **WHEN** the watch ticks
- **THEN** the run is still `running` and no `reaped` event is recorded

#### Scenario: a running run with no ask {#coding-loop/FR-381/S3}
- **GIVEN** a task run in state `running` with no ask, whose loop ended `failed` and whose owner is gone
- **WHEN** the watch starts
- **THEN** the run is `failed` and a `reaped` event names it

#### Scenario: a dirty tree stops the answer, nothing lost {#coding-loop/FR-381/S4}
- **GIVEN** a waiting run with a kept ref that changes `lib/app.ex`, and an uncommitted change to `lib/app.ex` in its worktree made after it parked
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the command exits 1 with one line naming the restore of the kept ref and `lib/app.ex`, raises no error, the run is `waiting` with its ask and ref, and the uncommitted change is still in the file

### Requirement: `coding-loop/FR-382` - the answer's turn resolves a base conflict

When `answer` brings the base into the run's branch (`coding-loop/FR-253`)
and the merge conflicts, it SHALL leave the merge in progress and SHALL
start the answer's coder turn with the answer, the conflicted paths, and
the instruction to resolve them, commit the merge, and then put the kept
diff back with the command that names the run's kept ref. When no
merge is needed or the merge is clean, and the run's kept diff conflicts
with the branch's tree, it SHALL leave the kept diff on the tree with
conflict markers in the conflicted paths and nothing staged, and start
the turn with the answer and those paths; `base_merged` is recorded
when a merge was made. A `base_conflict` event SHALL name the
paths in both cases. When the turn ends with a merge still in progress,
with the base not in the branch, or with a conflict marker left in a
named path, the runner SHALL reset the branch to the head before the
merge, clean the tree, and park the run with the base-conflict ask of
`coding-loop/FR-253`, the kept diff still under its ref.

#### Scenario: the coder resolves a conflicting merge {#coding-loop/FR-382/S1}
- **GIVEN** a waiting run whose branch and the moved base both change one line of one file, and a fake coder that resolves the file, commits the merge and closes the task
- **WHEN** a person answers "merge the base and resolve"
- **THEN** the coder's prompt names the file and the answer, the branch holds a merge commit with the base as a parent, and the task closes

#### Scenario: the conflict stays {#coding-loop/FR-382/S2}
- **GIVEN** the run of S1 and a fake coder that ends its turn without committing the merge
- **WHEN** a person answers
- **THEN** the run is `waiting` with the base-conflict ask naming the file, HEAD is the head before the merge, no merge is in progress, and the kept diff is still under its ref

#### Scenario: the kept diff conflicts with the merged base {#coding-loop/FR-382/S3}
- **GIVEN** a waiting run whose kept diff changes a line of a file that a base commit landed after it parked also changes, and a fake coder that removes the markers and closes the task
- **WHEN** a person answers
- **THEN** the coder's prompt names the file, the tree at the turn's start holds the file with conflict markers and nothing staged, a `base_merged` and a `base_conflict` event are recorded, and the task closes

#### Scenario: the kept diff conflicts with its own branch {#coding-loop/FR-382/S4}
- **GIVEN** a waiting run with a kept ref, an unmoved base, a commit added to its branch after it parked that changes the line the kept diff changes, and a fake coder that removes the markers and closes the task
- **WHEN** a person answers
- **THEN** the coder's prompt names the file, no `base_merged` event is recorded, a `base_conflict` event names the file, and the task closes

### Requirement: `coding-loop/FR-475` - stopping a loop unit ends every process its turns started as a pool user

When a loop unit stops, for any reason and on each restart, the unit SHALL end every process that its turns started under a pool user, and no other process of that user, through the helper and the sudoers rule that start those turns, and a reap that fails SHALL be logged without failing the stop. See design D1.

#### Scenario: a stopped unit leaves nothing of its turns running {#coding-loop/FR-475/S1}
- **WHEN** a loop unit stops while a pool user's process, started by one of its turns, is still running
- **THEN** that process and its descendants are gone when the stop completes

#### Scenario: another loop's processes of the same user stay {#coding-loop/FR-475/S2}
- **WHEN** two loops of one owner run turns as the same pool user and one unit stops
- **THEN** the other loop's processes of that user are still running

#### Scenario: a refused reap does not fail the stop {#coding-loop/FR-475/S3}
- **WHEN** the helper refuses or the pool user does not exist during the reap
- **THEN** the unit still stops, and the log names the pool user and the exit status

#### Scenario: the host grants nothing new {#coding-loop/FR-475/S4}
- **WHEN** the owner's pool sudoers entry and the `lagrange-as` helper are rendered
- **THEN** both are the same as before this requirement, so the reap runs under the existing grant

### Requirement: `coding-loop/FR-673` - a light gate check waits for a heavy run on the machine

Before it starts a gate check that is not a heavy run (`testing/FR-935`) on
its own machine, the loop SHALL read the one-minute load net of steal
(`coding-loop/FR-523`) and the machine's cores. While a proof runs or a heavy
run is aged (`coding-loop/FR-605`), and the load is over half of
`load_per_core` times the cores, the check SHALL NOT start: the loop SHALL
print once that it waits, with the load and the bound, and read again every
minute. A proof runs while a `prepush.slice` unit of any account on the
machine is active. On Linux the loop SHALL read the units from the cgroup tree
every account may read; where that tree is missing it SHALL ask its own
account's user manager. The check SHALL start once the load falls to the
bound, once no heavy run is there, or after 30 minutes of waiting. A heavy
gate, a check on a verify host and a `nil` `load_per_core` SHALL NOT wait. A
running check SHALL NOT be stopped.

#### Scenario: a light check waits for the heavy run's load {#coding-loop/FR-673/S1}
- **GIVEN** 4 cores, load 5.0, `load_per_core` 2.0 and an active proof unit
- **WHEN** the loop would start a `precommit` check
- **THEN** it does not start it while the load stays over 4, and starts it on the first reading at 3.0

#### Scenario: only a heavy run on the machine holds a check {#coding-loop/FR-673/S2}
- **GIVEN** load 50 on 4 cores and no proof unit, or load 5.0 on 4 cores and an aged heavy run
- **WHEN** the loop would start a `precommit` check
- **THEN** with no heavy run it starts at once, and with the aged run it waits until the run is no longer aged

#### Scenario: a check waits at most 30 minutes {#coding-loop/FR-673/S3}
- **GIVEN** 16 cores, load 40 and an active proof unit that stay so
- **WHEN** the loop would start a `precommit` check
- **THEN** it reads the load 30 times a minute apart and then starts the check

#### Scenario: a heavy or remote check never waits {#coding-loop/FR-673/S4}
- **GIVEN** 16 cores, load 40 and an active proof unit
- **WHEN** the loop starts a `prepush` check, a `precommit` check on a verify host, or a check with `load_per_core` nil
- **THEN** each starts at once

#### Scenario: a proof of another account counts {#coding-loop/FR-673/S5}
- **GIVEN** a cgroup tree whose only `prepush.slice` unit belongs to another account's user manager
- **WHEN** the loop reads whether a proof runs
- **THEN** it reads true, and with no unit under any `prepush.slice` it reads false

### Requirement: `coding-loop/FR-734` - a loop command waits for a loop database connection

A `mix lagrange.loop` command that cannot get a loop database
connection because the database is at its connection limit, or its
pool checkout times out, SHALL wait and try again with backoff
instead of ending. Within 10 seconds of its first refusal, and then
every 60 seconds, it SHALL print one line `waiting for a loop database
connection: <seconds>s`. It SHALL run once a connection frees. Past
10 minutes it SHALL end with exit 75 and the line `no loop database
connection after 10 minutes; the loop database is at its limit`,
never with a raw `DBConnection` error. Any other connection error
SHALL end the command at once with its text.

#### Scenario: a command waits and runs {#coding-loop/FR-734/S1}
- **GIVEN** a loop repo whose connection attempts are refused with `too many connections` three times, then succeed
- **WHEN** `mix lagrange.loop status` runs
- **THEN** it prints one wait line within 10 seconds, then the status, and exits 0

#### Scenario: a wait past the bound ends with the named error {#coding-loop/FR-734/S2}
- **GIVEN** a loop repo whose attempts are always refused for the limit, and a clock that advances
- **WHEN** a command passes 10 minutes of waiting
- **THEN** it exits 75 with the named line and no `DBConnection` text, having printed a wait line each minute

#### Scenario: a wrong password does not wait {#coding-loop/FR-734/S3}
- **GIVEN** a loop repo whose attempts fail with an authentication error
- **WHEN** a command runs
- **THEN** it ends at once with that error and prints no wait line

### Requirement: `coding-loop/FR-735` - setup's migration waits for the database the same way

`mix lagrange.loop setup` SHALL take the migration lock under the wait
of `coding-loop/FR-734`: a refusal for the limit, a checkout timeout
or a lock held by another migration SHALL wait with the same lines and
bound, and the migrations SHALL run once the lock is taken.

#### Scenario: a migration lock held by another setup {#coding-loop/FR-735/S1}
- **GIVEN** a second `setup` holding the migration lock for 20 seconds
- **WHEN** `setup` runs
- **THEN** it prints a wait line, migrates after the lock frees and exits 0
