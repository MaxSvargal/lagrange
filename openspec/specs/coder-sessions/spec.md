# coder-sessions Specification

## Purpose
How a coder session is formed, batched, budgeted, rotated and costed, and what the loop records about it.

## Requirements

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
one, except as `coding-loop/FR-348` allows. A batch SHALL start with the
first open task that waits on no one and SHALL take each next such task
while all of these hold: its change runs on the same coder model entry
(`coding-loop/FR-022`); when `loop: [batch_tasks:]` is set, the batch
holds fewer than that many tasks (unset by default: the budget alone
bounds a batch); and the session's budget admits it
(`coding-loop/FR-052`). Among the tasks that may run next, the runner
SHALL take first a task whose write set overlaps the batch's or whose
named apps are among the batch's apps, then the task of the highest
affinity (`coding-loop/FR-347`); a task that passes neither test SHALL
still join while the budget admits it. A task in another change SHALL
join only when both changes run in one line. A task's write set SHALL be
the paths its text names in backticks, the test files its change's
contract maps the task's scenario ids to, and the apps the contract
names for those scenarios. With `batch_tasks: 1` every task SHALL start
its own session. Moving to a task of another change SHALL happen at a
task boundary: the runner commits the closed task on its change's
branch, switches the worktree to the next change's branch, and the next
prompt SHALL name that change, its branch, and the files that differ
between the two branches. Each change SHALL keep its own review, finish
gate and landing (`coding-loop/FR-032`).

#### Scenario: overlapping tasks share a session {#coding-loop/FR-051/S1}
- **GIVEN** tasks 1.1, 1.2 and 1.3 whose scenarios all name `app: stock`, each marked `{tokens: 40000}`, and the default `session_tokens`
- **WHEN** the loop runs the change
- **THEN** one coder session runs the three tasks, and the branch holds three task commits and the run events three closing notes

#### Scenario: a task outside the batch's radius {#coding-loop/FR-051/S2}
- **GIVEN** task 1.1 naming only `app: stock`, task 1.2 naming only `app: ledger` and the path `packages/ledger/lib/ledger/entry.ex`, a peak of 90000 after 1.1 and 1.2 marked `{tokens: 60000}`
- **WHEN** 1.1 closes
- **THEN** 1.2 runs in the same session

#### Scenario: the cap {#coding-loop/FR-051/S3}
- **GIVEN** `batch_tasks: 2` and three overlapping tasks the budget admits together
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

#### Scenario: the nearer task first {#coding-loop/FR-051/S6}
- **GIVEN** a batch holding 1.1 naming only `lib/shop/orders/place.ex`, and tasks 1.2 naming only `lib/billing/invoice.ex` and 1.3 naming only `lib/shop/orders/cancel.ex`, neither waiting on the other, and a budget that admits one more task
- **WHEN** 1.1 closes
- **THEN** 1.3 runs next in the same session, and 1.2 starts in a new one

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
the next task's estimate exceeds the soft share of `session_tokens`
(`coding-loop/FR-053`), when the batch ends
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

### Requirement: `coding-loop/FR-242` - a partial note below the soft share is a stop, not an overflow

The runner SHALL count a turn's `partial` closing note as a `soft` overflow
(`coding-loop/FR-053`) only when a model call of that turn held at least the
soft share of `session_tokens`, the point at which the runner delivers the
stable-point message. A turn that ends with a `partial` note while every call
of it stayed below the soft share SHALL be a stop: the runner SHALL keep the
run's diff under its ref, SHALL commit no stable part, SHALL record a
`stopped` event with the task, the turn's peak and the soft share, SHALL NOT
record an overflow event, and SHALL park the task with the ask
`blocked: task ID: TEXT`, where TEXT is the first line of the note's
`blocked`, else of its `not_done`, else of its `next`, cut to 200
characters. The loop SHALL go on to the next task as after any park.

#### Scenario: a partial note far below the soft share parks with its reason {#coding-loop/FR-242/S1}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and task 1.1 whose turn makes calls of 29000, 40000 and 47520 tokens and ends with a `partial` note whose `not_done` is "waits for change x to land" and that carries no `blocked` and no `rest_tokens`
- **WHEN** the turn ends
- **THEN** run 1.1 parks with the ask `blocked: task 1.1: waits for change x to land`, a `stopped` event records 47520 and 176000, no `overflow` event exists, `status` lists no overflow, and task 1.2 runs

#### Scenario: a partial note past the soft share stays an overflow {#coding-loop/FR-242/S2}
- **GIVEN** the same budget, and task 1.1 whose turn makes calls of 100000, 180000 and 181000 tokens and ends with a `partial` note whose `rest_tokens` is 40000
- **WHEN** the turn ends
- **THEN** an `overflow` event of kind `soft` records the outcome `continue`, and no `stopped` event exists

#### Scenario: a recorded server turn that stopped at 35350 tokens replays to a stop {#coding-loop/FR-242/S3}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and the recorded turn `test/fixtures/loop/turns/stopped-short-6.2.jsonl` of loop `992c9dd5`, whose four calls peak at 35350 tokens and whose `partial` note carries no `blocked` and no `rest_tokens`, replayed through `Lagrange.Loop.ReplayCli` and the real `Lagrange.Loop.Agent.Cli` as task 1.1's turn
- **WHEN** the turn ends
- **THEN** run 1.1 parks with the ask `blocked: task 1.1: ` followed by the note's `not_done`, no `overflow` event exists, a `stopped` event records 35350 and 176000, and task 1.2 converges

### Requirement: `coding-loop/FR-244` - status shows a session's start context apart from its re-read tokens, and a turn's output from its result

Each coder turn event SHALL record `start_context`, the context (input,
cache-creation and cache-read tokens) of the turn's first model call. A turn's
output tokens SHALL be the `output_tokens` of its `result` event's usage when
that event reports them, and the sum over its calls otherwise. Per coder
session, `mix lagrange.loop status` SHALL show the start context of the
session's first turn next to its peak, budget and budget left, and SHALL print
the ramp-up of `coding-loop/FR-034` as tokens re-read, a sum over model calls
that the budget is never compared with.

#### Scenario: output tokens come from the result event {#coding-loop/FR-244/S1}
- **GIVEN** the recorded stream `test/fixtures/loop/streams/usage_peak.jsonl`, whose `assistant` events report 16, 8 and 27 output tokens over three calls and whose `result` event reports 316
- **WHEN** the runner reads the turn's figures
- **THEN** the turn records 316 output tokens

#### Scenario: the start context stands beside the budget, the ramp-up apart {#coding-loop/FR-244/S2}
- **GIVEN** `session_tokens: 220000` and a coder session whose one turn makes calls of 29559 and 34569 tokens with 100 output tokens each and edits no file
- **WHEN** a person runs `status`
- **THEN** the session's line shows start 29559, peak 34569, budget 220000 and 185431 left, and ramp-up 64328 tokens re-read

### Requirement: `coding-loop/FR-245` - one command turns a recorded coder turn into a replay fixture

`mix lagrange.loop record_turn TRANSCRIPT NAME` SHALL read one agent CLI
session transcript, from a path or from standard input when TRANSCRIPT is
`-`, and SHALL write `test/fixtures/loop/turns/NAME.jsonl` in the
`stream-json` shape `Lagrange.Loop.ReplayCli` replays: one `assistant` event
per model call with its id, its usage (input, cache-creation, cache-read and
output tokens) and its `tool_use` names, then one `result` event with the
summed usage and the closing note the turn's `StructuredOutput` call gave.
The fixture SHALL hold no prompt, no tool input other than the note, and no
tool result; it SHALL replace the home directory with `~`. When the fixture
would hold a string shaped like a credential (an `sk-` key, a bearer token,
an OAuth token) or an IPv4 address, the command SHALL write nothing and
SHALL name the field. A server turn becomes a fixture in one command:
`ssh HOST cat TRANSCRIPT | mix lagrange.loop record_turn - NAME`.

#### Scenario: a transcript becomes a fixture with usage, tool names and the note only {#coding-loop/FR-245/S1}
- **GIVEN** a transcript with a user prompt, three calls whose messages repeat per content block, a `Bash` call whose input and result name the home directory, and a closing `StructuredOutput` call
- **WHEN** a person runs `record_turn` on it
- **THEN** the fixture holds three `assistant` events with their usage and tool names and one `result` event with the note and the summed usage, and it contains neither the prompt, the `Bash` input, the tool result nor the home directory

#### Scenario: a credential-shaped string writes no fixture {#coding-loop/FR-245/S2}
- **GIVEN** the same transcript whose closing note's `next` holds `sk-ant-` followed by 40 characters
- **WHEN** a person runs `record_turn` on it
- **THEN** the command exits non-zero naming the `next` field of the note, and no fixture file exists

#### Scenario: a recorded fixture replays to the transcript's peak {#coding-loop/FR-245/S3}
- **GIVEN** the fixture `record_turn` wrote from the transcript of `coding-loop/FR-245/S1`
- **WHEN** it replays through `Lagrange.Loop.ReplayCli` as a coder turn
- **THEN** the turn event's `turn_peak` equals the largest call context of the transcript

### Requirement: `coding-loop/FR-254` - the runner can rotate the batch size between coder sessions

With `loop: [batch_rotate: true]` (default `false`) the runner SHALL give
each new coder session an arm in turn, `one` first: a session of arm
`one` SHALL hold one task, as with `batch_tasks: 1`, and a session of arm
`config` SHALL be batched under `loop: [batch_tasks:]` as without the
flag (`coding-loop/FR-051`). The `turn` and `closed` events of a session
SHALL carry its `arm`. `status` SHALL report per arm the closed tasks,
the tokens and the cost per closed task, the first-pass share and the
repair rounds per closed task, and SHALL say that the comparison is not
yet meaningful while an arm has fewer than 10 closed tasks. Without the
flag no event SHALL carry an arm and `status` SHALL report none.

#### Scenario: the arms alternate {#coding-loop/FR-254/S1}
- **GIVEN** `batch_rotate: true`, `batch_tasks: 6` and four overlapping tasks
- **WHEN** the loop runs the change
- **THEN** task 1.1 runs alone in a session of arm `one` and tasks 1.2 to 1.4 run in one session of arm `config`, and the `turn` and `closed` events of each carry that arm

#### Scenario: the flag is off {#coding-loop/FR-254/S2}
- **GIVEN** `batch_tasks: 6` and no `batch_rotate`
- **WHEN** the loop runs three overlapping tasks
- **THEN** one session runs them and no event carries an arm

#### Scenario: figures per arm {#coding-loop/FR-254/S3}
- **GIVEN** 12 closed tasks of arm `one` at 50000 tokens and 4 of arm `config` at 30000
- **WHEN** a person runs `status`
- **THEN** it shows both arms with their counts, tokens, cost, first-pass share and repair rounds per closed task

#### Scenario: a small arm is not yet meaningful {#coding-loop/FR-254/S4}
- **GIVEN** 12 closed tasks of arm `one` and 4 of arm `config`
- **WHEN** a person runs `status`
- **THEN** it says that arm `config` has 4 closed tasks and that the comparison is not yet meaningful, and says so for no arm with 10 or more

### Requirement: `coding-loop/FR-347` - a task joins a batch by its affinity to it

`loop: [batch_rule:]` SHALL take `:affinity` (the default) or `:overlap`,
and config load SHALL refuse any other value, and a `loop:
[batch_affinity:]` (default 0.2) outside the range above 0 to 1,
naming the setting and the value. Under `:overlap` the join test of
`coding-loop/FR-051` SHALL hold unchanged. Under `:affinity` a task SHALL
pass the join test when the `:overlap` test passes or when its affinity
to the batch is at least `batch_affinity`, where a write set's keys are
the apps it names, the app each of its paths lies under
(`packages/NAME/` or `apps/NAME/`) and, by its path from the repository
root, every directory between that app's root and each path, and the
affinity is the largest Jaccard index
between the task's keys and the keys of one task already in the batch (0
when either key set is empty). The model, line, cap and budget tests of
`coding-loop/FR-051` and `coding-loop/FR-052` SHALL apply under both
rules, and the `rotated` event of a task the affinity refused SHALL name
its affinity and `batch_affinity`.

#### Scenario: one directory, no shared path and no app {#coding-loop/FR-347/S1}
- **GIVEN** `batch_rule: :affinity`, a change whose contract names no app for tasks 1.1 and 1.2, and 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/lagrange_loop/lib/lagrange/loop/plan.ex`
- **WHEN** the loop runs the change
- **THEN** one coder session runs 1.1 and 1.2

#### Scenario: the old rule refuses the same pair {#coding-loop/FR-347/S2}
- **GIVEN** the tasks of S1 and `batch_rule: :overlap`
- **WHEN** the loop runs the change
- **THEN** 1.2 starts in a new session

#### Scenario: a shared app above the threshold {#coding-loop/FR-347/S3}
- **GIVEN** `batch_rule: :affinity`, 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex`, whose affinity is 2 keys of 6
- **WHEN** the loop runs the change with `batch_affinity: 0.2` and again with `batch_affinity: 0.5`
- **THEN** with 0.2 one session runs both, and with 0.5 1.2 starts in a new session and the `rotated` event names an affinity of 0.33 and `batch_affinity` 0.5

#### Scenario: no shared app or directory {#coding-loop/FR-347/S4}
- **GIVEN** `batch_rule: :affinity`, 1.1 naming only `packages/lagrange_loop/lib/lagrange/loop/batch.ex` and 1.2 only `packages/gatehouse/lib/gatehouse/run.ex`
- **WHEN** 1.1 closes
- **THEN** 1.2 starts in a new session

#### Scenario: affinity never joins less than overlap {#coding-loop/FR-347/S5}
- **GIVEN** every pair of write sets of up to two paths and up to two apps, drawn from six paths in three packages and those three apps
- **WHEN** the join test runs under `:overlap` and under `:affinity` with `batch_affinity: 1.0`
- **THEN** every pair the `:overlap` rule joins is joined by the `:affinity` rule

#### Scenario: a value config refuses {#coding-loop/FR-347/S6}
- **GIVEN** `loop: [batch_rule: :nearest]` in one checkout and `loop: [batch_affinity: 0]` in another
- **WHEN** the loop loads its settings in each
- **THEN** it refuses naming `batch_rule` and `:nearest` in the first and `batch_affinity` and 0 in the second, and no coder turn ran

### Requirement: `coding-loop/FR-349` - changes share a line by the affinity of their app sets

The watch SHALL put startable changes in one line of `coding-loop/FR-038`
when each change's app set and the app set of the line's first change
have a Jaccard index of at least `loop: [line_affinity:]` (default 0.5),
in place of equal app sets; the lock test and `line_tasks` of
`coding-loop/FR-038` SHALL hold unchanged. A dependent change SHALL join a
line under the same test against the line's first change, and its open
dependencies SHALL all be earlier changes of the line, as
`coding-loop/FR-038` states. A change whose contract names no app SHALL
take as its app set the keys of its open tasks' write sets
(`coding-loop/FR-347`), and a change whose contract names no app and whose
open tasks name no path SHALL run in a line of its own. Config load SHALL
refuse a `line_affinity` outside the range above 0 to 1, naming the
setting and the value.

#### Scenario: overlapping app sets share a line {#coding-loop/FR-349/S1}
- **GIVEN** approved changes C naming `app: stock` and `app: ledger` and D naming `app: stock`, no dependency or lock conflict, 3 and 4 open tasks, and `line_tasks: 12`
- **WHEN** the watch reads the base with the default `line_affinity`
- **THEN** one line runs C and then D

#### Scenario: the equal-set rule by setting {#coding-loop/FR-349/S2}
- **GIVEN** the changes of S1 and `line_affinity: 1.0`
- **WHEN** the watch reads the base
- **THEN** C and D start in two lines

#### Scenario: disjoint app sets {#coding-loop/FR-349/S3}
- **GIVEN** the changes of S1 and a change E naming only `app: billing`
- **WHEN** the watch reads the base
- **THEN** E starts in a line of its own

#### Scenario: a dependent joins by affinity {#coding-loop/FR-349/S4}
- **GIVEN** the changes of S1 with C the line's first change, and a change F depending only on C and naming only `app: ledger`
- **WHEN** the watch reads the base
- **THEN** F runs in C's line after C, and F's branch is cut from C's

#### Scenario: changes of a product that names no app share a line by their paths {#coding-loop/FR-349/S5}
- **GIVEN** approved changes G and H whose contracts name no app, G's 3 open tasks naming only paths under `lib/shop/orders/` and `test/shop/orders/`, H's 4 open tasks naming only paths under `lib/shop/orders/` and `test/shop/`, no dependency or lock conflict, and `line_tasks: 12`
- **WHEN** the watch reads the base with the default `line_affinity`
- **THEN** one line runs G and then H, and a coder session may run H's first task after G's last (`coding-loop/FR-051`)

#### Scenario: a change with no app and no path runs alone {#coding-loop/FR-349/S6}
- **GIVEN** the changes of S5 and a change K whose contract names no app and whose open tasks name no path
- **WHEN** the watch reads the base
- **THEN** K starts in a line of its own

### Requirement: `coding-loop/FR-350` - the arm compares the affinity rule with the overlap rule, and `status` says when to go back

`loop: [batch_rotate:]` SHALL take `false`, `true` (the arms of
`coding-loop/FR-254`) or `:rule`; with `:rule` the runner SHALL give each
new coder session an arm in turn, `overlap` first, and a session SHALL
join and pick its tasks under `batch_rule: :overlap` in arm `overlap` and
under `batch_rule: :affinity` in arm `affinity`, each under `batch_tasks`.
`status` SHALL show per arm the coder sessions, the closed tasks, and per
closed task the tokens, the ramp-up and the first-pass share, with the
not-yet-meaningful line of `coding-loop/FR-254`. When each arm holds at
least 6 sessions and 10 closed tasks, and arm `affinity` spent more
tokens per closed task than arm `overlap` or its first-pass share is more
than 10 points lower, `status` SHALL name the removal rule "affinity
batching does not pay" with both arms' figures and the setting `loop:
[batch_rule: :overlap]`.

#### Scenario: the rule arms alternate {#coding-loop/FR-350/S1}
- **GIVEN** `batch_rotate: :rule`, `batch_tasks: 6` and the tasks of `coding-loop/FR-348/S1`
- **WHEN** the loop runs the change
- **THEN** the first session, of arm `overlap`, runs 1.1 alone, the second, of arm `affinity`, runs 1.2, the third, of arm `overlap`, runs 1.3, and each `turn` and `closed` event carries its session's arm

#### Scenario: figures per rule arm {#coding-loop/FR-350/S2}
- **GIVEN** closed events of 7 `overlap` sessions holding 12 tasks at 900000 tokens and 400000 ramp-up per closed task, and of 6 `affinity` sessions holding 20 tasks at 300000 and 120000, both arms at first pass 80%
- **WHEN** a person runs `status`
- **THEN** it shows both arms with their sessions, closed tasks, tokens, ramp-up and first-pass share per closed task, and names no removal rule for them

#### Scenario: a worse affinity arm {#coding-loop/FR-350/S3}
- **GIVEN** closed events of 6 `overlap` sessions holding 10 tasks at 300000 tokens per closed task and first pass 80%, and of 6 `affinity` sessions holding 18 tasks at 350000 and first pass 75%
- **WHEN** a person runs `status`
- **THEN** it names "affinity batching does not pay" with both arms' tokens and first-pass share and the setting `loop: [batch_rule: :overlap]`

#### Scenario: too few sessions to judge {#coding-loop/FR-350/S4}
- **GIVEN** the events of S3 with only 5 `affinity` sessions
- **WHEN** a person runs `status`
- **THEN** it names no removal rule for the arms

#### Scenario: the old rule restored {#coding-loop/FR-350/S5}
- **GIVEN** `batch_rule: :overlap`, no `batch_rotate`, and the tasks of `coding-loop/FR-348/S1`
- **WHEN** the loop runs the change
- **THEN** three sessions run 1.1, 1.2 and 1.3 in `tasks.md` order, and no event carries an arm

### Requirement: `coding-loop/FR-281` - a plan run that did not land runs once per change text

The watch SHALL NOT start a plan run for a change whose newest ended
plan run did not land, while the change's directory on the base is the
tree that run started from, unless a person answered that run and it
does not wait again. The change SHALL wait with a reason that names the
run, its outcome and the directory. A replan whose resumed planner
session faults before its first call SHALL go on once in a new session
from the last closing note.

#### Scenario: a plan run that ended without landing {#coding-loop/FR-281/S1}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run stalled
- **WHEN** the watch ticks twice on the same base
- **THEN** neither tick plans the change, and its waiting reason names the run and `openspec/changes/c/`

#### Scenario: the change's text changes {#coding-loop/FR-281/S2}
- **GIVEN** that change held by its stalled plan run
- **WHEN** a commit on the base edits `openspec/changes/c/proposal.md` and the watch ticks
- **THEN** the tick plans the change

#### Scenario: a resumed planner session that faults {#coding-loop/FR-281/S3}
- **GIVEN** change C planned by session P in an earlier plan run
- **WHEN** a replan resumes P and the agent answers that it has no such session
- **THEN** the run goes on in a new session whose prompt holds the earlier closing note

### Requirement: `coding-loop/FR-283` - an answer to an overflow starts a new session

An answer other than `rewrite:` to a parked task whose ask starts with
`overflow:` SHALL start a new session with the continue prompt, the
handoff and the answer, and SHALL NOT resume the session that overflowed.

#### Scenario: continue after an overflow {#coding-loop/FR-283/S1}
- **GIVEN** a task parked on `overflow: choose continue, split or rewrite`
- **WHEN** a person answers `continue`
- **THEN** the next turn resumes no session and its prompt holds the earlier session's partial note and the answer

### Requirement: `coding-loop/FR-287` - a restarted unit resumes the task's session

The runner SHALL record each turn's session on its running task run,
and a start of the same task in the same loop SHALL resume that session.

#### Scenario: exit 75 after a turn {#coding-loop/FR-287/S1}
- **GIVEN** a task whose first turn ran in session S and whose check then exits 75
- **WHEN** the loop starts again
- **THEN** the task's next turn resumes S

### Requirement: `coding-loop/FR-289` - a task whose check already passes is told so

When a task's start check passes with nothing failing, the task's first
prompt SHALL say that the check already passes and ask the coder to
prove the task done by its verify step, or name what is still missing,
before changing code.

#### Scenario: a passing start check {#coding-loop/FR-289/S1}
- **GIVEN** a task whose start check passes with no findings
- **WHEN** the runner starts the task
- **THEN** the first prompt says the check already passes and asks for the proof or the missing part

### Requirement: `coding-loop/FR-279` - a session's prompt stays inside its budget

A prompt that lists findings SHALL list at most the first 20, each on
one line of at most 300 characters, followed by the count of the rest
and the gate log that holds them. A turn that halts at the hard limit
with no tool call and a start context at or over the session budget
SHALL park its task `blocked`, with an ask that names the prompt's size
and the budget, and SHALL NOT ask for continue, split or rewrite.

#### Scenario: a start check of many findings {#coding-loop/FR-279/S1}
- **GIVEN** a start check that reports 1360 findings with a gate log
- **WHEN** the loop starts the task's session
- **THEN** the first prompt lists 20 findings, says "and 1340 more findings" and names the gate log

#### Scenario: a first prompt over the budget {#coding-loop/FR-279/S2}
- **GIVEN** a session budget of 220000 tokens
- **WHEN** the first turn halts at a start context of 223872 tokens with no tool call
- **THEN** the overflow outcome is `blocked` and the parked run's ask names 223872 and 220000 and offers no choice
