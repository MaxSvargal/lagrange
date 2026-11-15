## ADDED Requirements

### Requirement: `coding-loop/FR-469` - under a standing setting the loop splits an overflow itself

When `loop: [standing: [overflow: :split]]` is set and the change's blast
radius is not in `standing: [reserve:]` (default `[:critical]`), a task
whose overflow outcome `coding-loop/FR-053` or `coding-loop/FR-243` gives
as `split` or `choose` SHALL NOT park. The runner SHALL instead run one
planner turn on the kept tree that writes, under the task's line in
`tasks.md`, subtasks with the next free ids under the task that cover the
rest, each with a Verify step and a `{tokens: N}` estimate within
`task_share` of `session_tokens`, and that changes no other file. The
runner SHALL check the split with the plan check, commit it as the runner
(`coding-loop/FR-007`), record the `overflow` event with the outcome
`split`, `decided_by: standing` and the estimate of the rest as the sum
of the subtasks' estimates, append a `standing_decided` row to the ask
stream naming the task and the subtasks, and run the subtasks in order
with the kept diff restored for the first. The task SHALL be ticked with
its last subtask. A planner turn that fails, changes another file or
writes a split the plan check refuses, and an overflow of a subtask
`split_depth` (default 2) levels below the task first split, SHALL park
with the ask of `coding-loop/FR-243`, naming the attempt and its first
finding. Without the setting, under `overflow: :ask`, or for a reserved
radius, an overflow SHALL park as `coding-loop/FR-053` and
`coding-loop/FR-243` state. The setting SHALL NOT decide an ask the loop
reserves to a person: a change request (`coding-loop/FR-005`), a test
rewrite, a `{person:}` task, or a blocked note.

#### Scenario: an overflow with no estimate splits by itself {#coding-loop/FR-469/S1}
- **GIVEN** `standing: [overflow: :split]`, `session_tokens: 220000`, `task_share: 0.25`, a change of radius `coupled`, and task 1.1 whose turn ends with a `partial` note with no `rest_tokens`, and a scripted planner that writes 1.1.1 `{tokens: 30000}` and 1.1.2 `{tokens: 25000}`
- **WHEN** the turn ends
- **THEN** no ask opens, the branch holds a runner commit adding 1.1.1 and 1.1.2 under 1.1, the `overflow` event records `split`, `decided_by: standing` and an estimate of 55000, the ask stream holds a `standing_decided` row, and 1.1.1's run starts with the kept diff on its tree

#### Scenario: the task closes with its last subtask {#coding-loop/FR-469/S2}
- **GIVEN** the split of S1
- **WHEN** 1.1.1 and 1.1.2 converge
- **THEN** 1.1, 1.1.1 and 1.1.2 are ticked, and 1.2's run starts after them

#### Scenario: a split the plan check refuses keeps the ask {#coding-loop/FR-469/S3}
- **GIVEN** the setting and turn of S1, and a planner that writes 1.1.1 `{tokens: 90000}`
- **WHEN** the turn ends
- **THEN** no commit is made, 1.1 parks with the ask `overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)` followed by the attempt and the plan check's finding naming 90000 and the cap 55000

#### Scenario: a planner that edits another file keeps the ask {#coding-loop/FR-469/S4}
- **GIVEN** the setting and turn of S1, and a planner that writes valid subtasks and also changes `lib/a.ex`
- **WHEN** the turn ends
- **THEN** no commit is made, `lib/a.ex` is as the kept diff left it, and 1.1 parks with the ask naming `lib/a.ex`

#### Scenario: a subtask past the depth keeps the ask {#coding-loop/FR-469/S5}
- **GIVEN** `standing: [overflow: :split, split_depth: 2]` and task 1.1.1.1, two levels below 1.1 that the loop split, whose turn overflows with no estimate
- **WHEN** the turn ends
- **THEN** no planner turn runs and 1.1.1.1 parks with the ask of `coding-loop/FR-243`

#### Scenario: a reserved radius and an unset setting keep the ask {#coding-loop/FR-469/S6}
- **GIVEN** the turn of S1 in a change of radius `critical` under `standing: [overflow: :split]`, and the same turn in a `coupled` change with no `standing:`
- **WHEN** each turn ends
- **THEN** both tasks park with the ask of `coding-loop/FR-243`, and no planner turn runs

### Requirement: `coding-loop/FR-470` - under a standing setting an agent resolves a base conflict

When `loop: [standing: [base_moved: :merge]]` is set, the change's blast
radius is not in `standing: [reserve:]`, and the merge of
`coding-loop/FR-253` before a task's turn conflicts on paths that
`coding-loop/FR-364` gives no rule answer for, the runner SHALL leave the
merge in progress and run one coder turn with the conflicted paths and
the instruction to resolve them and commit the merge, as
`coding-loop/FR-382` gives an answer's turn, and SHALL then run the
product's commit gate on the merged tree. When the turn ends with the
merge committed, the base in the branch, no conflict marker in a
conflicted path and the gate green, the runner SHALL record `base_merged`
with `resolved_by: agent`, append a `standing_decided` row naming the
paths and the merge commit, and go on with the task's turn. Otherwise it
SHALL reset the branch to the head before the merge, clean the tree,
and park the task with the ask of `coding-loop/FR-253` followed by the
attempt and its first finding. The runner SHALL make at most one such
attempt per base commit and change, and a conflict on a path reserved
to a person (`openspec/specs/**`, a `contract.yaml`, a person file of
`verification/FR-1118`, or a path the product's settings make read-only)
SHALL park with the ask and no turn.

#### Scenario: an agent resolves a conflict and the task goes on {#coding-loop/FR-470/S1}
- **GIVEN** `standing: [base_moved: :merge]`, a base commit that changes `lib/a.ex` which the loop branch changes too, and a scripted coder that resolves the conflict and commits the merge
- **WHEN** the runner starts the next task
- **THEN** the commit gate ran on the merged tree, a `base_merged` event records `resolved_by: agent`, the ask stream holds a `standing_decided` row naming `lib/a.ex`, no ask opens, and the task's turn starts on the merged branch

#### Scenario: a red gate after the merge keeps the ask {#coding-loop/FR-470/S2}
- **GIVEN** the conflict of S1 and a coder whose merge commit leaves a compile error
- **WHEN** the runner starts the next task
- **THEN** HEAD is the head before the merge, the tree is clean with no merge in progress, and the task waits with the ask of `coding-loop/FR-253` naming `lib/a.ex` and the compile error

#### Scenario: a marker left keeps the ask {#coding-loop/FR-470/S3}
- **GIVEN** the conflict of S1 and a coder that commits `lib/a.ex` with a conflict marker
- **WHEN** the runner starts the next task
- **THEN** HEAD is the head before the merge and the task waits with the ask naming the marker in `lib/a.ex`

#### Scenario: one attempt per base commit {#coding-loop/FR-470/S4}
- **GIVEN** the task of S2 parked after a failed attempt, and no new base commit
- **WHEN** a later loop of the change starts the task
- **THEN** no coder turn runs for the conflict, and the task waits with the same ask

#### Scenario: a reserved path or radius keeps the ask {#coding-loop/FR-470/S5}
- **GIVEN** the setting of S1 and a conflict on `openspec/specs/coding-loop/spec.md`, and the conflict of S1 in a change of radius `critical`
- **WHEN** the runner starts each next task
- **THEN** both tasks wait with the ask of `coding-loop/FR-253`, and no coder turn runs for either conflict

## MODIFIED Requirements

### Requirement: `coding-loop/FR-243` - an overflow with no estimate of the rest parks for a choice

When a task overflows (`coding-loop/FR-053`) and its note carries no integer
`rest_tokens`, or the turn left no note, the runner SHALL record the outcome
`choose` with the reason "no estimate of the rest" and SHALL park the task
with the ask to choose continue, split or rewrite, unless a standing
setting splits it (`coding-loop/FR-469`). The runner SHALL record
`split` only for an integer estimate larger than the room of a new
session, and the split SHALL park with its ask under the same exception.

#### Scenario: a soft overflow without an estimate parks for a choice {#coding-loop/FR-243/S1}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and task 1.1 whose turn makes calls of 100000, 180000 and 181000 tokens and ends with a `partial` note with no `rest_tokens` and no `blocked`
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `choose`, and run 1.1 parks with the ask `overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)`

#### Scenario: an estimate that does not fit still splits {#coding-loop/FR-243/S2}
- **GIVEN** the same budget and turn, with a `partial` note whose `rest_tokens` is 300000
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `split`, and the ask begins `overflow: split the rest of task 1.1`

### Requirement: `coding-loop/FR-253` - the runner brings a moved base into the loop branch

Before a task's turn and before an answer's turn (`coding-loop/FR-005`),
the runner SHALL fetch the remote the loop's base names, and when the base
holds commits the checked-out loop branch lacks and the worktree is clean,
SHALL merge the base into the branch as the runner (`coding-loop/FR-007`)
and record a `base_merged` event naming the base, its commit and the
branch's head before and after. An answer's kept diff SHALL go back on the
tree on top of the merged branch. When the merge conflicts before a task's
turn, and neither a rule (`coding-loop/FR-364`) nor a standing setting
(`coding-loop/FR-470`) resolves it, the runner SHALL leave HEAD and the
tree as they were before the merge, record a `base_conflict` event with
the conflicting paths, and park the task with an ask naming those paths.
When the merge or the kept diff
conflicts before an answer's turn, the answer's turn SHALL take the
conflict as `coding-loop/FR-382` says. When the base holds no commit the
branch lacks, the runner SHALL neither merge nor record. The coder's stop
rule SHALL say that the runner merges the base, so the coder makes no merge
of its own unless an answer's prompt or a standing setting's turn hands
it a conflicted merge.

#### Scenario: a base moved during a task is merged before the next turn {#coding-loop/FR-253/S1}
- **GIVEN** a change with two tasks and a commit landed on the base during the first task's turn
- **WHEN** the runner starts the second task
- **THEN** the landed file is in the worktree when the second turn starts, one `base_merged` event names the landed commit, the branch holds it, and every coder prompt says the runner merges the base

#### Scenario: a base moved while a task waited is merged before the answer's turn {#coding-loop/FR-253/S2}
- **GIVEN** a task parked on a change request with a kept diff, and a commit landed on the base afterwards
- **WHEN** the person answers the task
- **THEN** the answer's turn sees the landed file and the kept diff, and one `base_merged` event names the landed commit

#### Scenario: a conflict parks the task with its paths, the tree unchanged {#coding-loop/FR-253/S3}
- **GIVEN** a base commit that changes a file the loop branch changes too, and no `standing:` setting
- **WHEN** the runner starts the next task
- **THEN** the task waits with an ask naming the file, a `base_conflict` event lists it, no coder turn runs, HEAD is the head before the merge, and the tree is clean with no merge in progress

#### Scenario: an unchanged base is not merged {#coding-loop/FR-253/S4}
- **GIVEN** a change with two tasks and no commit landed on the base
- **WHEN** the loop runs both tasks
- **THEN** no `base_merged` or `base_conflict` event is recorded and the branch holds no merge commit
