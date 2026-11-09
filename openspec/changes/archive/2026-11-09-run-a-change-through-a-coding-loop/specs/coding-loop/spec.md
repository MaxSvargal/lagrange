## Purpose

Run a product's OpenSpec change unattended through the engine, one task at
a time, on the machine that holds the checkout: one coder session runs a
bounded batch of tasks that share a blast radius, the runner grades each
task with the product's gate, a failed check returns to the same coder,
and a task that needs a person waits without stopping the rest of the
change.

## ADDED Requirements

### Requirement: `coding-loop/FR-001` — a change runs in its own worktree and branch

`mix lagrange.loop run CHANGE` SHALL create a worktree on a branch
`loop/<change>/<run>` cut from `--base`, or else from the base ref
`verification/FR-1003` resolves, prepare it as `testing/FR-1003` prepares a session's checkout, and commit
each task whose check passed. `--from RUN` SHALL continue on that run's
branch.

#### Scenario: a fresh run {#coding-loop/FR-001/S1}
- **WHEN** the loop runs a change with two open tasks that both pass
- **THEN** the run's branch holds two commits, one per task, and the invoking checkout is unchanged

#### Scenario: continuing a run {#coding-loop/FR-001/S2}
- **WHEN** a person fixes the contract on a run's branch and runs the loop with `--from` that run
- **THEN** the new run starts from that branch's tip

#### Scenario: the configured base {#coding-loop/FR-001/S3}
- **WHEN** `.gatehouse.exs` sets `base: "develop"`, `HEAD` is on another branch, and the loop runs a change with no `--base`
- **THEN** the run's branch is cut from `develop` and its check grades against `develop`

### Requirement: `coding-loop/FR-002` — each open task is one run, and a coder session runs a batch of them

The loop SHALL take a change's tasks in `tasks.md` order and start one
run of its own for each task that is not ticked and waits on no one: a
row of the loop's database, keyed by repository root and change, whose
state moves through `ash_state_machine` and whose events `log` prints.
A coder session SHALL run the tasks of one batch (`coding-loop/FR-051`), one
task run after another. The coder SHALL run the product's own skill for
its role, the one `loop: [skills: [code:]]` names (default
`openspec-apply-change`): the session's first prompt SHALL invoke that
skill with the change and the first task's number, followed by the
handoff of `coding-loop/FR-033`, in a session that loads the product's
`CLAUDE.md`, hooks and settings (`coding-loop/FR-007`). Each later task
of the batch SHALL be sent to the same session as one prompt naming the
change, the task's number, the task's start-check findings when they are
not empty, and the session's budget left (`coding-loop/FR-052`). When
neither the worktree's `.claude/skills/` nor a plugin the worktree's
project settings enable holds such a skill, the prompts SHALL hold the
loop's built-in text instead: the task's text, the brief of the contexts
it names and, in a session's first prompt, the handoff; the fallback
SHALL be a run event. A plugin's skill SHALL be invoked by its
plugin-qualified name. The fixed text of every coder prompt
SHALL state that the runner commits each task, so the coder makes no
commit of its own, and that any git command the coder runs names the
worktree with one `-C` holding its absolute path. No prompt SHALL hold
the gate's commands or their output before they ran.

#### Scenario: a waiting task is skipped {#coding-loop/FR-002/S1}
- **WHEN** task 1.2 carries `{operator: ...}` and task 1.3 is open
- **THEN** the loop starts a run for 1.3 and none for 1.2

#### Scenario: the product's skill {#coding-loop/FR-002/S2}
- **GIVEN** a worktree holding `.claude/skills/openspec-apply-change/SKILL.md`
- **WHEN** the loop starts task 2.1 of change C
- **THEN** the coder's first prompt invokes `openspec-apply-change` with C and 2.1 before the handoff, and holds no built-in task text

#### Scenario: no skill {#coding-loop/FR-002/S3}
- **GIVEN** a worktree with no skill the setting names, in `.claude/skills/` or in an enabled plugin
- **WHEN** the loop starts task 2.1
- **THEN** the coder's first prompt holds the built-in task text and the handoff, and `log` shows the fallback

#### Scenario: commits through the runner {#coding-loop/FR-002/S4}
- **WHEN** the loop sends any coder prompt
- **THEN** its fixed text states that the runner commits each task and that a git command names the worktree with one `-C` and its absolute path, and a task's commit on the branch is the runner's

### Requirement: `coding-loop/FR-003` — the runner grades the coder's work

After each coder turn the run's check SHALL run `mix gatehouse.run GATE
--base BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, where
GATE is `loop: [gate:]` (default `precommit`) and BASE the run's base,
and SHALL carry to the coder only each blocking finding's file, line and
message and its step's fix, read from the JSON lines `--json` prints
(`verification/FR-1005`).

#### Scenario: a failing step {#coding-loop/FR-003/S1}
- **WHEN** the coder's diff fails `mix format --check-formatted`
- **THEN** the repair's input names the file and the fix, and the coder never saw the gate's command line

#### Scenario: a weakened test {#coding-loop/FR-003/S2}
- **WHEN** the coder's diff removes assertions (`verification/FR-1002`)
- **THEN** the check fails and the run's outcome, if it ends there, is refused for gaming

### Requirement: `coding-loop/FR-004` — a failed check goes back to the same coder, then to one restart

A repair SHALL resume the coder's session of the same task with the
carried findings and the coder's last answer, up to `loop: [repairs:]`
rounds (default 2). When those are spent, the loop SHALL restart the
task once: a fresh session on the model `loop: [models: [fallback:]]`
names, with the coder's prompt prefix and tools, whose prompt holds the
handoff (`coding-loop/FR-033`) and a failure summary (the open findings,
the diff's file list and the last gate output's failing steps), and not
the earlier transcript. The restart ends the batch's session
(`coding-loop/FR-052`): the restart's session holds that one task, and
the next task starts a new session on the coder's model. When the
restart's check fails too, the task SHALL park on a gate
(`engine/FR-561`) unless its coder filed a change request
(`coding-loop/FR-005`), and the loop SHALL go on with the next open
task. A task that overflowed (`coding-loop/FR-053`) SHALL take the
outcome that requirement decides instead of a repair or a restart.

#### Scenario: a repair {#coding-loop/FR-004/S1}
- **WHEN** the first check of a task fails and the second passes
- **THEN** both coder turns ran in one harness session

#### Scenario: the bound spent {#coding-loop/FR-004/S2}
- **WHEN** the check fails after every repair and after the restart
- **THEN** the task's run waits on a person, and the next open task's run starts

#### Scenario: the restart {#coding-loop/FR-004/S3}
- **GIVEN** `repairs: 2` and a task whose first check and both repairs fail
- **WHEN** the loop restarts the task
- **THEN** the fourth turn runs in a new session on the fallback model, its prompt holds the failure summary and none of the earlier turns, and when its check passes the task is committed

### Requirement: `coding-loop/FR-005` — a disputed contract parks its task, not the change

When the coder, or the restart's coder, files a change request as a file
under the change's `scr/`, with its evidence (a failing compile or test,
or a measured gain), the task's run SHALL wait with an ask naming the
request's file, and the loop SHALL go on with the next open task. `mix
lagrange.loop answer RUN` SHALL decide the ask and resume the same coder
session with the answer and the request's file.

#### Scenario: a change request {#coding-loop/FR-005/S1}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open
- **THEN** 2.1 waits on a person and 2.2's run starts

#### Scenario: the answer {#coding-loop/FR-005/S2}
- **WHEN** a person answers 2.1's ask
- **THEN** 2.1's coder resumes its own session, and the answer is in its input

### Requirement: `coding-loop/FR-006` — every loop ends with a named outcome

A loop SHALL end as converged (every task ticked and the gate passes at the
end), waiting on a person, stalled (a turn moved no line, or one finding
failed three times), refused for gaming, or harness fault, and
`mix lagrange.loop run` SHALL exit with that outcome's code. Each step and
verdict SHALL be a run event that `mix lagrange.loop log` prints.

#### Scenario: a mix of outcomes {#coding-loop/FR-006/S1}
- **WHEN** a change's tasks end one converged and one waiting on a person
- **THEN** the loop's outcome is waiting on a person, and `log` lists both runs with their verdicts

### Requirement: `coding-loop/FR-007` — the coder runs through the agent CLI on the loop's machine

The loop SHALL run the coder through the agent CLI on the machine the
loop runs on, launched by the loop with the worktree as the working
directory, `--setting-sources project` and `--output-format
stream-json`, and SHALL refuse to start when `loop: [tier:]` names any
tier but `:delegated_cli`. Every agent session the loop starts SHALL have
`GATEHOUSE_ACTOR=agent` and `GATEHOUSE_LOOP` set in its environment, and
every commit the runner makes SHALL be made with `GATEHOUSE_LOOP` set,
so the background commit gate of `testing/FR-1033` does not start while
the pre-commit guards still run.

#### Scenario: the product's hooks {#coding-loop/FR-007/S1}
- **WHEN** the product's agent settings hold a hook that denies a path, and the coder tries to read it
- **THEN** the read is denied as it would be in an attended session

#### Scenario: an API tier {#coding-loop/FR-007/S2}
- **WHEN** the loop's configuration names the `:api` tier
- **THEN** `mix lagrange.loop run` refuses to start and names the setting

#### Scenario: no background gate under the loop {#coding-loop/FR-007/S3}
- **GIVEN** a product whose commits start the background gate of `testing/FR-1033`
- **WHEN** a coder session runs `git commit` and the runner commits the task
- **THEN** both environments held `GATEHOUSE_LOOP`, the coder's also `GATEHOUSE_ACTOR=agent`, no background gate started for either commit, and the `readonly` guard still ran for both

### Requirement: `coding-loop/FR-021` — the loop refuses to spend on a start that cannot finish

Before the first coder turn of a change, the loop SHALL check and refuse,
naming each failed check: the change fails `openspec validate --strict`;
the base ref is missing; a tool the product's settings name is missing;
the coder's environment holds a variable matching the product's
`forbidden_env` patterns; the loop's database is unreachable; the
base is red: the finish gate `loop: [finish_gate:]` (default `prepush`,
which grades the whole tree and not a diff) fails on the base head in a
scratch worktree.
A refusal SHALL spend no coder turn and SHALL be a run event.

#### Scenario: a credential in the environment {#coding-loop/FR-021/S1}
- **GIVEN** `forbidden_env: ["PROD_*"]` and `PROD_DATABASE_URL` set
- **WHEN** a person runs a change
- **THEN** the loop refuses naming the variable, not its value, and no coder turn ran

#### Scenario: a red base {#coding-loop/FR-021/S2}
- **WHEN** the finish gate fails on the base head before any task
- **THEN** the loop refuses naming the gate's findings, so no coder repairs what it did not break

### Requirement: `coding-loop/FR-022` — the product pins the models, per role and blast radius

The product's loop settings SHALL name the model and effort of each
agent role: `loop: [models: [coder:, planner:, reviewer:, fallback:]]`.
Each entry SHALL be either one model entry or a keyword list by blast
radius (`contained:`, `coupled:`, `critical:`), every radius named;
`planner:` SHALL default to `coder:` and `reviewer:` to `fallback:`. A
session SHALL run on the entry for its role and its change's
`blast_radius`. Config load SHALL refuse settings in which, for any
radius, the reviewer's or the fallback's model equals the coder's, or
the reviewer's equals the planner's. A start that names a model the
settings do not SHALL be refused. A session SHALL keep one model from
its first turn to its last. Each turn SHALL be a run event recording the
role, the radius, the model, effort, input, cache-creation, cache-read
and output tokens, the session's peak context so far
(`coding-loop/FR-052`), the cost the harness reports
(`total_cost_usd`), wall time and number of tool calls.

#### Scenario: an override {#coding-loop/FR-022/S1}
- **WHEN** a person runs a change with `--model` naming a model the settings do not
- **THEN** the loop refuses naming the setting

#### Scenario: a turn recorded {#coding-loop/FR-022/S2}
- **WHEN** a coder turn completes
- **THEN** `log` shows its role, radius, model, effort, input, cache-creation, cache-read and output tokens, the session's peak context, cost, wall time and tool calls

#### Scenario: a model per blast radius {#coding-loop/FR-022/S3}
- **GIVEN** `models: [coder: [contained: M1, coupled: M2, critical: M2], fallback: M3]`, a `contained` change C and a `critical` change D
- **WHEN** the loop runs a task of each
- **THEN** C's coder session runs on M1, D's on M2, and both reviewers run on M3

#### Scenario: a reviewer on the coder's model {#coding-loop/FR-022/S4}
- **GIVEN** `models: [coder: [contained: M1, coupled: M2, critical: M2], reviewer: [contained: M2, coupled: M2, critical: M3], fallback: M3]`
- **WHEN** the loop loads its settings
- **THEN** it refuses naming `reviewer:` and the radius `coupled`, and no coder turn ran

### Requirement: `coding-loop/FR-033` — each coder session starts fresh from a handoff the loop builds

Each batch (`coding-loop/FR-051`) SHALL start a new coder session; only
a later task of the same batch, the repairs of `coding-loop/FR-004` and
the answer of `coding-loop/FR-005` SHALL resume one. Before each task's
first turn the runner SHALL hold a check of the current tree: the
previous task's passing check when the tree's hash is unchanged, and
otherwise a new run of the task's check. A session's first prompt SHALL
hold a handoff the loop builds from files and git, not from a
transcript: the change's files, `git log` of the run's branch since the
base, the ticked and open tasks, that check's findings, and the closing
note of the last task the previous session closed. The loop SHALL NOT
ask a model to summarise a session and SHALL NOT send the agent CLI a
compaction; the closing notes are the only summary that crosses a
session boundary. Each task SHALL end with a final JSON answer, validated
against the loop's schema, holding a closing note (what was done, what
is fragile, what is next), stored as a run event. At each task boundary
the runner SHALL run the task's check, commit the task on its change's
branch and tick it before it sends the session the next task. Every
session of one role SHALL start with the same system prompt and tool
set, and every prompt SHALL put its fixed text before the text of the
task. A task that parks SHALL end its session's batch, keep that session
for its answer, and leave the worktree at the branch tip, with its diff
kept under a ref of its run that the answer restores before its session
resumes.

#### Scenario: the next session's handoff {#coding-loop/FR-033/S1}
- **GIVEN** task 1.1 converged with a closing note and its session's batch ended
- **WHEN** task 1.2's run starts
- **THEN** its coder runs in a new session in the same worktree and branch, and its first prompt holds the branch's log since the base and 1.1's closing note

#### Scenario: a red tree at the start {#coding-loop/FR-033/S2}
- **GIVEN** a tree whose check fails before task 1.2's first turn
- **WHEN** task 1.2 starts
- **THEN** its first prompt holds that check's findings, and the task is committed only after a check passes on the whole tree

#### Scenario: a parked task's diff {#coding-loop/FR-033/S3}
- **GIVEN** task 2.1 parks with an uncommitted diff and task 2.2 is open
- **WHEN** task 2.2 starts and a person later answers 2.1
- **THEN** 2.2 starts in a new session on the branch tip without 2.1's diff, and 2.1's session resumes on a tree holding its diff again

#### Scenario: one prefix per role {#coding-loop/FR-033/S4}
- **WHEN** the coders of two sessions start
- **THEN** both invocations carry the same system prompt and tool set, and differ only in the prompt

#### Scenario: a task boundary inside a session {#coding-loop/FR-033/S5}
- **GIVEN** a batch of tasks 1.1 and 1.2 in one session
- **WHEN** 1.1's closing note validates and its check passes
- **THEN** the branch holds 1.1's commit with 1.1 ticked before the session receives 1.2's prompt, and the check is not run again on the same tree before 1.2's first turn

#### Scenario: no summary between sessions {#coding-loop/FR-033/S6}
- **WHEN** a session's batch ends and the next task starts a new session
- **THEN** no model turn ran between the two sessions, and the new session's first prompt holds the last closing note as the old session wrote it

### Requirement: `coding-loop/FR-034` — `status` says what each closed task and each session cost and whether the loop's steps pay

`mix lagrange.loop status` SHALL show, per change, the input,
cache-creation, cache-read and output tokens, the cost and the wall time
per closed task, and, per coder session: the tasks it closed, its
ramp-up (the tokens of its model calls before its first file edit), its
cache-read share (cache-read tokens over input, cache-creation and
cache-read tokens), its tokens per closed task, its peak context and
its budget (`coding-loop/FR-052`). Over the last 20 closed tasks on the
machine it SHALL show: the share whose first check passed, the repair
rounds per task, how many restarts ran and how many of them converged;
the tokens and the ramp-up per closed task, apart for sessions that
closed one task and sessions that closed more; and, per tier (role,
blast radius and model, `coding-loop/FR-022`), the cost per closed task,
the share whose first check passed, the repair rounds per task and the
reviewer's blocking findings per change (`coding-loop/FR-019`). When
fewer than 20% of the restarts among those tasks converged, `status`
SHALL name the removal rule "restart rarely pays" with its figures. When,
with at least five sessions of each kind, the sessions that closed more
than one task spent more tokens per closed task than those that closed
one, or their first-pass share is more than 10 points lower, `status`
SHALL name the rule "batching does not pay" with its figures. A figure
from turns that reported no usage SHALL be marked incomplete.

#### Scenario: tokens per closed task {#coding-loop/FR-034/S1}
- **GIVEN** a change with two closed tasks whose turns reported 30000 and 50000 tokens
- **WHEN** a person runs `status`
- **THEN** it shows 40000 tokens per closed task with the input, cache-creation, cache-read and output split, and the cost

#### Scenario: a restart that rarely pays {#coding-loop/FR-034/S2}
- **GIVEN** 20 closed tasks with ten restarts, one of which converged
- **WHEN** a person runs `status`
- **THEN** it names the removal rule "restart rarely pays" with one of ten restarts converged

#### Scenario: a batch costs less ramp-up than a session per task {#coding-loop/FR-034/S3}
- **GIVEN** two runs of one change with three overlapping tasks and a scripted CLI whose every new session spends 24000 tokens before its first edit and 30000 more per task, one run with `batch_tasks: 1` and one with `batch_tasks: 6`
- **WHEN** a person runs `status`
- **THEN** it shows a ramp-up per closed task of 24000 for the first run and 8000 for the second, and fewer tokens per closed task for the second

#### Scenario: figures per tier {#coding-loop/FR-034/S4}
- **GIVEN** closed tasks of `contained` changes on model M1 and of `critical` changes on model M2
- **WHEN** a person runs `status`
- **THEN** it shows cost per closed task, first-pass share, repair rounds and reviewer findings once for coder M1 `contained` and once for coder M2 `critical`

#### Scenario: batching that does not pay {#coding-loop/FR-034/S5}
- **GIVEN** among the last 20 closed tasks, six one-task sessions at 50000 tokens per closed task and six multi-task sessions at 70000
- **WHEN** a person runs `status`
- **THEN** it names the rule "batching does not pay" with both figures

### Requirement: `coding-loop/FR-051` — the runner batches tasks that share a blast radius into one coder session

The runner SHALL form each batch from open tasks in run order (the order
of `tasks.md` within a change, and the order of the line's changes
across them, `coding-loop/FR-038`) and SHALL NOT reorder tasks to form
one. A batch SHALL start with the first open task that waits on no one
and SHALL take each next such task while all of these hold: the task's
write set overlaps the batch's, or the apps it names are among the
batch's apps; its change runs on the same coder model entry
(`coding-loop/FR-022`); the batch holds fewer than `loop:
[batch_tasks:]` tasks (default 6); and the session's budget admits it
(`coding-loop/FR-052`). A task in another change SHALL join only when
both changes run in one line. A task's write set SHALL be the paths its
text names in backticks, the test files its change's contract maps the
task's scenario ids to, and the apps the contract names for those
scenarios; a task whose write set is empty SHALL join the batch. With
`batch_tasks: 1` every task SHALL start its own session. Moving to a
task of another change SHALL happen at a task boundary: the runner
commits the closed task on its change's branch, switches the worktree to
the next change's branch, and the next prompt SHALL name that change,
its branch, and the files that differ between the two branches. Each
change SHALL keep its own review, finish gate and landing
(`coding-loop/FR-032`).

#### Scenario: overlapping tasks share a session {#coding-loop/FR-051/S1}
- **GIVEN** tasks 1.1, 1.2 and 1.3 whose scenarios all name `app: stock`, and `batch_tasks: 6`
- **WHEN** the loop runs the change
- **THEN** one coder session runs the three tasks, and the branch holds three task commits and the run events three closing notes

#### Scenario: a task outside the batch's radius {#coding-loop/FR-051/S2}
- **GIVEN** task 1.1 naming only `app: stock` and task 1.2 naming only `app: ledger` and the path `packages/ledger/lib/ledger/entry.ex`
- **WHEN** 1.1 closes
- **THEN** 1.2 starts in a new session

#### Scenario: the cap {#coding-loop/FR-051/S3}
- **GIVEN** `batch_tasks: 2` and three overlapping tasks
- **WHEN** the loop runs the change
- **THEN** 1.1 and 1.2 run in one session and 1.3 in a new one

#### Scenario: a batch across a line {#coding-loop/FR-051/S4}
- **GIVEN** a line of changes C and D whose scenarios all name `app: stock`, C's last open task 1.2 and D's first 1.1
- **WHEN** C's 1.2 closes
- **THEN** D's 1.1 runs in the same session after the worktree switched to D's branch, its prompt names D, D's branch and the files that differ, and C and D are each reviewed and land on their own

#### Scenario: a repair inside a batch {#coding-loop/FR-051/S5}
- **GIVEN** a batch of tasks 1.1 and 1.2
- **WHEN** 1.1's first check fails and its repair passes
- **THEN** the repair ran in the batch's session, and 1.2 runs in the same session after it

### Requirement: `coding-loop/FR-052` — a session holds at most its budget and rotates at a task boundary

`loop: [session_tokens:]` (default 220000) SHALL be the most context a
coder session may hold: the peak, over the session's model calls, of the
input, cache-creation and cache-read tokens the agent CLI's JSON stream
reports for each call, not the tokens billed over the session. Config
load SHALL refuse a `session_tokens` that exceeds, for the model of any
role and radius (`coding-loop/FR-022`), that model's context window
less its output reserve (the model entry's maximum output tokens),
naming the setting, the model and both figures. The runner SHALL read
each call's usage from the stream and keep the session's peak. At a task
boundary the runner SHALL end the session and start the next task in a
new session (`coding-loop/FR-033`) when the session's peak context plus
the next task's estimate exceeds `session_tokens`, when the batch ends
(`coding-loop/FR-051`), when a task parked, when the restart ran
(`coding-loop/FR-004`), or when a task overflowed
(`coding-loop/FR-053`). The runner SHALL end a session inside a task
only at the hard limit of `coding-loop/FR-053`. A task's estimate SHALL
be the `{tokens: N}` its line in `tasks.md` carries, or, when it carries
none, the mean tokens per closed task of the session. Each prompt the
loop sends a coder SHALL state `session_tokens` and the budget left
(`session_tokens` less the peak). Each task's run event SHALL record its
estimate, its actual size (its peak context less the session's context
when it started) and the session's peak. `status` SHALL show each live
session's peak context, budget and budget left.

#### Scenario: rotation by budget {#coding-loop/FR-052/S1}
- **GIVEN** `session_tokens: 220000`, a session whose peak context is 180000 after task 1.2, and task 1.3 marked `{tokens: 50000}`
- **WHEN** 1.2 closes
- **THEN** 1.3 starts in a new session

#### Scenario: a budget the model cannot hold {#coding-loop/FR-052/S2}
- **GIVEN** `session_tokens: 220000` and a coder model whose context window is 200000 with an output reserve of 32000
- **WHEN** the loop loads its settings
- **THEN** it refuses naming `session_tokens`, the model, 220000 and 168000, and no coder turn ran

#### Scenario: the budget in the prompt {#coding-loop/FR-052/S3}
- **GIVEN** `session_tokens: 220000` and a session whose peak context is 90000 after task 1.1
- **WHEN** the session receives task 1.2
- **THEN** 1.2's prompt states 220000 and 130000 left

#### Scenario: the peak is read per call from a recorded stream {#coding-loop/FR-052/S4}
- **GIVEN** a `stream-json` transcript recorded from the agent CLI over one session of at least three model calls, whose largest per-call input, cache-creation and cache-read tokens are below the usage the `result` event sums over the session
- **WHEN** the runner reads the transcript
- **THEN** the session's peak equals the largest call's sum of input, cache-creation and cache-read tokens, not the `result` event's total, and the run event records that figure

### Requirement: `coding-loop/FR-053` — an overflowing task stops at a stable point, keeps its work, and ends in a named outcome

When a session's context passes `loop: [soft_share:]` (default 0.8) of
`session_tokens` during a task, the runner SHALL tell the coder, at its
next tool result, to reach a stable point now: finish the current edit,
stop, and end the turn with a closing note marked `partial` that holds
what is done, what is not, what it learned, the next step, the files
that form a stable part, and its estimate of the tokens the rest needs.
The loop's `PostToolUse` hook SHALL deliver that message through the
channel a recorded run of the agent CLI showed reaching the model inside
a running turn: the hook's `additionalContext`, or, when the recording
shows that it does not, the hook's `decision: "block"` with the message
as `reason`. The recordings SHALL be kept with the loop's tests and
SHALL name the agent CLI version they were made with.
When the context reaches `session_tokens`, the runner SHALL stop the
session. A task SHALL count as overflowed when its turn ended with a
`partial` note (kind `soft`), was stopped (kind `hard`), or the agent
CLI compacted the session during it (kind `compacted`, read from the
stream's compaction event); compaction SHALL be only a last fallback
and the loop SHALL never send one. An overflowed task whose note is
complete and whose check passes SHALL close as any task. Otherwise the
runner SHALL run the task's check, keep the worktree's diff under a ref
of its run, as for a park (`coding-loop/FR-033`), and SHALL never delete
that ref; when the partial note names a stable part and the check passes
on the branch tip plus those files alone, the runner SHALL commit them on
the change's branch as a ticked subtask of the task. The runner SHALL
then record one outcome as a run event with its reason:

- `continue`: a new session from the handoff, the kept diff restored and
  the partial note; the default when the rest's estimate fits within the
  soft share of a new session's budget less its handoff, and the kept
  tree's check passes or holds no more blocking findings than
  `loop: [repairs:]`;
- `split`: the task parks with the reason `overflow` and an ask to split
  the rest around what is done; the default when the rest's estimate
  does not fit;
- `rewrite`: the task's subtask commits are reverted on the branch and
  the task starts again in a new session whose prompt holds the partial
  notes, the kept diff staying under its ref; chosen only by a planner or
  reviewer with a stated reason (a wrong approach, a diff that fails
  broadly, or redoing being cheaper than repairing), never by the
  runner's default. When neither default holds, the task parks for that
  choice.

An overflowed task SHALL NOT enter the repair ladder of
`coding-loop/FR-004` until its outcome is decided. `status` SHALL list
the overflowed tasks among the last 20 closed or parked tasks with their
kind, estimate, actual size and outcome, and SHALL count `continue`,
`split` and `rewrite` per task kind (the apps of the task's write set,
`coding-loop/FR-051`) with the tokens the kept work held and the tokens
each outcome spent until the task closed.

#### Scenario: a soft limit reaches a stable point {#coding-loop/FR-053/S1}
- **GIVEN** `session_tokens: 220000`, `soft_share: 0.8`, and a task whose context passes 176000
- **WHEN** the coder's next tool result returns
- **THEN** the coder receives the stable-point message, its turn ends with a `partial` note, the diff is kept under the run's ref, and the run event names the kind `soft`

#### Scenario: a partial task continues {#coding-loop/FR-053/S2}
- **GIVEN** a `partial` note whose rest is estimated at 30000 tokens and a kept tree whose check passes
- **WHEN** the runner decides the outcome
- **THEN** the outcome is `continue`, a new session starts whose first prompt holds the handoff and the partial note on a tree holding the kept diff, and no repair round was spent

#### Scenario: a stable part is committed {#coding-loop/FR-053/S3}
- **GIVEN** a `partial` note naming `lib/stock/lot.ex` as a stable part, and a check that passes on the tip plus that file alone
- **WHEN** the runner keeps the diff
- **THEN** the change's branch gains one commit holding that file as a ticked subtask of the task, and the rest of the diff is still under the run's ref

#### Scenario: the rest is too large {#coding-loop/FR-053/S4}
- **GIVEN** a `partial` note whose rest is estimated at 250000 tokens
- **WHEN** the runner decides the outcome
- **THEN** the outcome is `split` with the estimate as its reason, the task parks with the reason `overflow`, and the run's ref still holds the diff

#### Scenario: a hard stop keeps the work {#coding-loop/FR-053/S5}
- **GIVEN** a coder that ignores the stable-point message
- **WHEN** its context reaches `session_tokens`
- **THEN** the runner stops the session, the worktree's diff is under the run's ref, the run event names the kind `hard`, and an outcome is recorded

#### Scenario: outcomes counted {#coding-loop/FR-053/S6}
- **GIVEN** among the last 20 tasks, two `continue` and one `split` for tasks naming `app: stock`
- **WHEN** a person runs `status`
- **THEN** it lists the three overflowed tasks with kind, estimate, actual size and outcome, and counts two `continue` and one `split` for `stock` with their tokens

#### Scenario: the stable-point channel is the recorded one {#coding-loop/FR-053/S7}
- **GIVEN** two `stream-json` transcripts recorded from the agent CLI with the loop's hook installed, one per channel, each naming its CLI version, where the hook's output carries a marker token and the model's text before the turn ends names that token in one or both of them
- **WHEN** the loop's hook builds the stable-point output
- **THEN** it uses `additionalContext` when that transcript's model text names the token, else the `block_reason` channel, and the test fails when the hook's channel differs
