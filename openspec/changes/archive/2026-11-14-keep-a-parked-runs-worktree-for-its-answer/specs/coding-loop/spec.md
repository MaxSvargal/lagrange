## ADDED Requirements

### Requirement: `coding-loop/FR-374` - gc and the orphan rule keep a parked run's worktree

`mix lagrange.loop gc` SHALL count a loop as parked when any of its task
runs is in state `waiting` or `stalled`, whatever the loop's outcome,
and SHALL keep that loop's worktree and branches, listing it as
`parked` with the task run and the first line of its ask. When the
watch finds a loop's owner gone (`orphaned`), it SHALL leave that loop's
`waiting` and `stalled` task runs in their state.

#### Scenario: an orphaned loop with a waiting run {#coding-loop/FR-374/S1}
- **GIVEN** a loop whose outcome is `failed` after an `orphaned` event, one task run of it in state `waiting` with an ask, its worktree and its branch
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

## MODIFIED Requirements

### Requirement: `coding-loop/FR-253` - the runner brings a moved base into the loop branch

Before a task's turn and before an answer's turn (`coding-loop/FR-005`),
the runner SHALL fetch the remote the loop's base names, and when the base
holds commits the checked-out loop branch lacks and the worktree is clean,
SHALL merge the base into the branch as the runner (`coding-loop/FR-007`)
and record a `base_merged` event naming the base, its commit and the
branch's head before and after. An answer's kept diff SHALL go back on the
tree on top of the merged branch. When the merge conflicts before a task's
turn, the runner SHALL leave HEAD and the tree as they were before the
merge, record a `base_conflict` event with the conflicting paths, and park
the task with an ask naming those paths. When the merge or the kept diff
conflicts before an answer's turn, the answer's turn SHALL take the
conflict as `coding-loop/FR-382` says. When the base holds no commit the
branch lacks, the runner SHALL neither merge nor record. The coder's stop
rule SHALL say that the runner merges the base, so the coder makes no merge
of its own unless an answer's prompt hands it a conflicted merge.

#### Scenario: a base moved during a task is merged before the next turn {#coding-loop/FR-253/S1}
- **GIVEN** a change with two tasks and a commit landed on the base during the first task's turn
- **WHEN** the runner starts the second task
- **THEN** the landed file is in the worktree when the second turn starts, one `base_merged` event names the landed commit, the branch holds it, and every coder prompt says the runner merges the base

#### Scenario: a base moved while a task waited is merged before the answer's turn {#coding-loop/FR-253/S2}
- **GIVEN** a task parked on a change request with a kept diff, and a commit landed on the base afterwards
- **WHEN** the person answers the task
- **THEN** the answer's turn sees the landed file and the kept diff, and one `base_merged` event names the landed commit

#### Scenario: a conflict parks the task with its paths, the tree unchanged {#coding-loop/FR-253/S3}
- **GIVEN** a base commit that changes a file the loop branch changes too
- **WHEN** the runner starts the next task
- **THEN** the task waits with an ask naming the file, a `base_conflict` event lists it, no coder turn runs, HEAD is the head before the merge, and the tree is clean with no merge in progress

#### Scenario: an unchanged base is not merged {#coding-loop/FR-253/S4}
- **GIVEN** a change with two tasks and no commit landed on the base
- **WHEN** the loop runs both tasks
- **THEN** no `base_merged` or `base_conflict` event is recorded and the branch holds no merge commit
