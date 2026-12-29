# coding-loop Specification

## Purpose

The coding loop runs a change through an agent from a person's chat, within limits the person sets: the orchestrator skill, the lane protocol and the loop's MCP server. This spec holds the loop's requirements that have landed so far, starting with installing the shipped skills and the loop's MCP entry for Claude Code and Cursor.

## Requirements

### Requirement: `coding-loop/FR-233` - a hold lets the watch start only changes that have a priority

`mix lagrange.loop pause --unprioritized [--by orchestrator] [--reason
TEXT]` SHALL place the hold `unprioritized` for the repository, and
`mix lagrange.loop resume --unprioritized [--by orchestrator]` SHALL lift
it and print how many holds it lifted. While the hold is active, the
watch SHALL NOT start a code loop or a plan run for a change whose
metadata sets no `priority:`, SHALL list each such startable change as
waiting with a reason that names who set the hold, the reason given and
the command that lifts it, and SHALL start the changes that have a
priority as it does without the hold, within `limits` and the locks.
The generic `resume` SHALL NOT lift this hold. `status` SHALL list every
active hold of the repository with who set it, why and what lifts it.
`mix lagrange.loop run CHANGE` SHALL start the change whatever the hold.

#### Scenario: a change with no priority is skipped {#coding-loop/FR-233/S1}
- **GIVEN** the hold is active and approved, startable changes A with no priority, B with `priority: 2` and C with `priority: 1`
- **WHEN** the watch decides the starts
- **THEN** it starts C then B, and lists A as waiting with the reason of the hold

#### Scenario: no hold changes nothing {#coding-loop/FR-233/S2}
- **GIVEN** no hold and the changes of S1
- **WHEN** the watch decides the starts
- **THEN** it starts B, C and A in the order of `coding-loop/FR-016`

#### Scenario: a plan run follows the hold {#coding-loop/FR-233/S3}
- **GIVEN** the hold is active and draft changes A with no priority and B with `priority: 1`, both needing a plan
- **WHEN** the watch decides the starts
- **THEN** it plans B and not A

#### Scenario: pause and resume round-trip {#coding-loop/FR-233/S4}
- **GIVEN** approved changes plain (no priority) and first (`priority: 1`), and `pause --unprioritized --reason hardening` run
- **WHEN** the watch reads the base, then the generic `resume` runs, then `resume --unprioritized`
- **THEN** the first read starts first and lists plain as waiting, in `status` and the inbox, with the hold's reason; the generic `resume` lifts nothing; and after `resume --unprioritized` the watch starts plain

#### Scenario: a person's run is never held {#coding-loop/FR-233/S5}
- **GIVEN** the hold is active and an approved change with no priority
- **WHEN** a person runs `mix lagrange.loop run` on it
- **THEN** a loop starts it and converges

### Requirement: `coding-loop/FR-236` - a loop run prints a line per phase

`Lagrange.Loop.Runner.run/3` SHALL take a `progress:` function of one
argument and, when given, SHALL call it with one short line for each of: a
task started (its id and its title cut to 60 characters), a coder session
started or resumed, a coder turn ended (tokens, or unknown when the CLI
reported none), a check passed or failed (the findings count), a task
ticked, a task overflowed, a task parked with its ask, stalled or refused,
a harness fault, and the loop ended with its outcome and exit code. Each line
SHALL come from the event the runner records for that phase. Without the
function the runner SHALL print nothing. `mix lagrange.loop run` SHALL pass
`Mix.shell().info/1`.

#### Scenario: a converging run {#coding-loop/FR-236/S1}
- **GIVEN** a task whose first turn fails the check and whose second passes it
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the task line with its title cut to 60 characters, the session line, a turn line, `check failed: 1 findings`, `check passed`, the ticked line and last `loop ended: converged, exit 0`

#### Scenario: a parked task {#coding-loop/FR-236/S2}
- **GIVEN** a task whose closing note is blocked
- **WHEN** the loop runs with a `progress:` function
- **THEN** it receives the overflow line, the parked line with the ask, and last `loop ended: waiting, exit 10`

#### Scenario: no function, no output {#coding-loop/FR-236/S3}
- **WHEN** the loop runs with no `progress:` function
- **THEN** it prints nothing

### Requirement: `coding-loop/FR-237` - a task commit's subject is a short sentence

The subject of a task commit, written for the loop and for a lane by
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no
other prefix (the `Change:` and `Task:` trailers carry the change and
the task), TEXT being, in this order, the first sentence of the
`--subject` option of `mix gatehouse.openspec.task_commit`, of the task's
`{subject: TEXT}` marker or of the `subject` field of the loop's closing
note, cut at a word boundary to at most 50 characters, or else the
change's title followed by the task id. The change's title SHALL be the
change name without a leading run of digits and its hyphen, hyphens read
as spaces and the first letter capitalised, cut at a whole word so that
the subject is at most 50 characters, with trailing dangling words
removed. A commit of several tasks SHALL take the title followed by
`<first id> to <last id>`. The subject SHALL never be derived from the
task's text. When the repository's commit-msg hook refuses the commit,
`mix gatehouse.openspec.task_commit` SHALL exit non-zero with the hook's
reason and SHALL name `--subject` and the `{subject:}` marker as the ways
to give another subject, and nothing SHALL be committed.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task given the subject "Prove the test kit under rootless, after 3.5. As each account starts it runs more" by `--subject`
- **WHEN** its commit message is built
- **THEN** the subject is `Prove the test kit under rootless, after 3.5`, and a longer given sentence ends at the last whole word within 50 characters

#### Scenario: the loop writes it {#coding-loop/FR-237/S2}
- **GIVEN** a loop run of a task with a long text and a closing note with no `subject`
- **WHEN** the task commits
- **THEN** the commit subject is the change's title and the task id, the same subject a lane's `mix gatehouse.openspec.task_commit` writes for that task

#### Scenario: every open change name fits the hook {#coding-loop/FR-237/S3}
- **GIVEN** every change name under `openspec/changes` including the longest, and task ids `1.1` and `12.10`
- **WHEN** `TaskCommit.message/3` builds each message with no subject given
- **THEN** every subject is 50 characters or fewer, ends in the task id, and the repository's commit-msg hook accepts it

#### Scenario: an option gives an English subject for a task in another language {#coding-loop/FR-237/S4}
- **GIVEN** a fixture repository whose commit-msg hook refuses a subject holding a character outside ASCII, as a product hook refuses text in another language, and a staged task 2.1 whose text starts with such a character
- **WHEN** a person runs `mix gatehouse.openspec.task_commit c 2.1 --subject "Add the stock check"`
- **THEN** the commit is made with the subject `Add the stock check` and the trailers `Change: c` and `Task: 2.1`

#### Scenario: a marker gives the subject {#coding-loop/FR-237/S5}
- **GIVEN** the repository of S4 and task 2.1 carrying `{subject: Add the stock check}`
- **WHEN** `mix gatehouse.openspec.task_commit c 2.1` runs, and when the loop commits the same task
- **THEN** both commits have the subject `Add the stock check`, and the marker is not in the subject

#### Scenario: the closing note gives the subject in the loop {#coding-loop/FR-237/S6}
- **GIVEN** the repository of S4, task 2.1 with no marker, and a coder whose closing note holds `subject: Add the stock check`
- **WHEN** the loop commits the task
- **THEN** the commit subject is `Add the stock check`

#### Scenario: a refused subject names the ways out {#coding-loop/FR-237/S7}
- **GIVEN** the repository of S4 and task 2.1 with no marker
- **WHEN** `mix gatehouse.openspec.task_commit c 2.1 --subject` runs with a subject holding a character outside ASCII
- **THEN** it exits non-zero naming the hook's reason, `--subject` and `{subject:}`, and HEAD is unchanged

#### Scenario: a numbered change name loses its number {#coding-loop/FR-237/S8}
- **GIVEN** change `08-add-notifications-and-integration-framework` and its task 5.3
- **WHEN** its commit message is built with no subject given
- **THEN** the subject is `Add notifications and integration framework 5.3`

#### Scenario: a long change name is cut at a whole word {#coding-loop/FR-237/S9}
- **GIVEN** change `fix-three-product-lane-tooling-defects-found-on-1115` and its task 3.6
- **WHEN** its commit message is built with no subject given
- **THEN** the subject is `Fix three product lane tooling defects found 3.6`, 50 characters or fewer, with no dangling `on`

#### Scenario: a task in another language commits with no subject given {#coding-loop/FR-237/S10}
- **GIVEN** the repository of S4, change `add-stock-check` and its staged task 2.1 whose text is in Russian, with no marker
- **WHEN** `mix gatehouse.openspec.task_commit add-stock-check 2.1` runs
- **THEN** the commit is made with the subject `Add stock check 2.1`, and the hook accepted it

#### Scenario: several tasks name the first and the last {#coding-loop/FR-237/S11}
- **GIVEN** change `pace-calls-per-connection` with tasks 1.1, 1.2 and 2.1 newly ticked and staged
- **WHEN** `TaskCommit.commit_ticked/4` commits them with no subject given
- **THEN** the subject is `Pace calls per connection 1.1 to 2.1`, and a `Task:` trailer names each task

#### Scenario: no subject given, the change title and task id {#coding-loop/FR-237/S12}
- **GIVEN** change `deliver-outbound-messages-with-receipts` and its task 2.1 "Write `platform/FR-297/S1` to `S3` first in `test/delivery_retry_test.exs`; then add the backoff"
- **WHEN** its commit message is built with no option, marker or note
- **THEN** the subject is `Deliver outbound messages with receipts 2.1`

### Requirement: `coding-loop/FR-239` - a base already proven skips the preflight finish gate

The preflight of `coding-loop/FR-021` SHALL NOT run the finish gate on the base, and SHALL print one line naming why, when the base commit is already proven: it is the commit `refs/remotes/origin/green` names in the loop checkout, or the finish gate's ledger records a pass at it. The preflight SHALL fetch nothing to decide this, and SHALL run the gate as before for any other base.

#### Scenario: a base equal to green skips the gate {#coding-loop/FR-239/S1}
- **GIVEN** a checkout whose `refs/remotes/origin/green` is the base commit
- **WHEN** the preflight runs
- **THEN** it returns no reasons, the finish gate is not called, and one line says the base is proven by green

#### Scenario: a recorded pass skips the gate {#coding-loop/FR-239/S2}
- **GIVEN** a checkout whose finish gate ledger records a pass at the base commit
- **WHEN** the preflight runs
- **THEN** it returns no reasons, the finish gate is not called, and one line says the base is proven by the ledger

#### Scenario: an unproven base runs the gate {#coding-loop/FR-239/S3}
- **GIVEN** a checkout with no `refs/remotes/origin/green` at the base and no recorded pass
- **WHEN** the preflight runs
- **THEN** the finish gate is called on the base

### Requirement: `coding-loop/FR-031` — a stream that spends without converging is paused

Over the last `cost_window` (default 10) converged or parked tasks of a
stream, the loop SHALL pause the stream when the median tokens per
converged task exceeds `cost_ceiling`, or the share of parked tasks
exceeds `park_ceiling` (default 0.3). A change with no `stream:` SHALL be
a stream of its own. `cost_ceiling` SHALL have no default; unset, only the
parked share is read. The stream SHALL be held (`coding-loop/FR-011`)
naming the number and its ceiling, the watch SHALL start nothing in it,
and only a person's `resume --stream NAME` SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** four of a stream's last ten tasks parked
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 0.4 and 0.3

#### Scenario: no ceiling {#coding-loop/FR-031/S3}
- **GIVEN** no `cost_ceiling` and a change with no `stream:` whose last ten converged tasks used 900000 tokens each
- **WHEN** the watch reads the base
- **THEN** nothing is held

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
session with the answer and the request's file. A finish repair task
that parks SHALL wait the same way, and the answer SHALL find it from the
loop's record of the repair when the change's `tasks.md` does not hold
it. The answer SHALL find the run's task before it resumes the run, and
a task it cannot find SHALL leave the run waiting.

#### Scenario: a change request {#coding-loop/FR-005/S1}
- **WHEN** the coder of task 2.1 files a change request and task 2.2 is open
- **THEN** 2.1 waits on a person and 2.2's run starts

#### Scenario: the answer {#coding-loop/FR-005/S2}
- **WHEN** a person answers 2.1's ask
- **THEN** 2.1's coder resumes its own session, and the answer is in its input

#### Scenario: a blocked finish repair takes the answer {#coding-loop/FR-005/S3}
- **GIVEN** a failing finish command and a repair task `finish-1` whose coder parks it as blocked
- **WHEN** the loop ends and a person answers `finish-1`'s ask
- **THEN** its run was waiting, its coder resumes its own session with the answer, and the run converges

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

#### Scenario: the settings layer lifts the Bash timeouts {#coding-loop/FR-053/S8}
- **WHEN** the loop builds its settings layer
- **THEN** its `env` sets `BASH_DEFAULT_TIMEOUT_MS` to `600000` and `BASH_MAX_TIMEOUT_MS` to `3600000`, and the `PostToolUse` hook is still present

### Requirement: `coding-loop/FR-243` - an overflow with no estimate of the rest parks for a choice

When a task overflows (`coding-loop/FR-053`) and its note carries no integer
`rest_tokens`, or the turn left no note, the runner SHALL record the outcome
`choose` with the reason "no estimate of the rest" and SHALL park the task
with the ask to choose continue, split or rewrite. The runner SHALL record
`split` only for an integer estimate larger than the room of a new session.

#### Scenario: a soft overflow without an estimate parks for a choice {#coding-loop/FR-243/S1}
- **GIVEN** `session_tokens: 220000` and `soft_share: 0.8`, and task 1.1 whose turn makes calls of 100000, 180000 and 181000 tokens and ends with a `partial` note with no `rest_tokens` and no `blocked`
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `choose`, and run 1.1 parks with the ask `overflow: choose continue, split or rewrite for task 1.1 (no estimate of the rest)`

#### Scenario: an estimate that does not fit still splits {#coding-loop/FR-243/S2}
- **GIVEN** the same budget and turn, with a `partial` note whose `rest_tokens` is 300000
- **WHEN** the turn ends
- **THEN** the `overflow` event records the outcome `split`, and the ask begins `overflow: split the rest of task 1.1`

### Requirement: `coding-loop/FR-249` — one command lands branches up to the push

`mix lagrange.land BRANCH... [--name NAME]` SHALL fetch `origin`, refuse
before creating anything a BRANCH that does not resolve, and make the
worktree `land/NAME` from `origin/main` at `<repo>-wt/land-NAME` through
the lane worktree command of `testing/FR-1109`, so it starts from the
invoking checkout's build. NAME defaults to the first BRANCH's last path
segment. In that tree it SHALL run `git merge --no-edit` for each BRANCH
in order, then `mix precommit`, then `mix openspec.check`, each with
`GATEHOUSE_ACTOR=orchestrator`, then fetch `origin` and check that
`origin/main` is an ancestor of the tree's head. When every step passes it
SHALL print the push command for that tree and push nothing. The first
failing step SHALL stop it with the step, the tree and the fix. Run again
with the same NAME, it SHALL reuse the tree on `land/NAME`, so a fix made
there continues the landing.

#### Scenario: a green landing prints the push {#coding-loop/FR-249/S1}
- **WHEN** `mix lagrange.land lane/one lane/two` runs and every step passes
- **THEN** `land/one` holds both branches, `mix precommit` and `mix openspec.check` ran there in that order as the orchestrator, the output names `git -C <tree> push origin HEAD:main`, and `origin`'s `main` is unchanged

#### Scenario: a red gate stops the landing {#coding-loop/FR-249/S2}
- **WHEN** `mix precommit` fails in the tree
- **THEN** the command fails naming `mix precommit`, the tree and the fix, `mix openspec.check` does not run, and the same command run again after the fix reuses the tree and passes

#### Scenario: origin/main moved during the gates {#coding-loop/FR-249/S3}
- **WHEN** `origin`'s `main` gains a commit the tree lacks while the gates run
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: an unknown branch or a conflict {#coding-loop/FR-249/S4}
- **WHEN** a BRANCH does not resolve, or a BRANCH conflicts with the ones merged before it
- **THEN** an unknown BRANCH fails before any tree is created, and a conflict fails naming the branch and the commit that concludes the merge, before any gate runs

### Requirement: `coding-loop/FR-251` — landing merges a moved main before and after the gates

`mix lagrange.land` SHALL fetch `origin` and merge `origin/main` into
the landing tree after the branches and before the first gate. When
`origin/main` has moved once the gates pass, it SHALL merge it again and
rerun both gates on the new tree, for at most two gate rounds, and then
stop with the merge of `origin/main` as the fix. A merge of `origin/main`
that conflicts SHALL be aborted and SHALL stop the command with the
conflicting paths and the fix before any gate runs. It SHALL print the
push command only when `origin/main` is an ancestor of the tree after
the last round, and push nothing.

#### Scenario: main moved before the gates {#coding-loop/FR-251/S1}
- **WHEN** `origin`'s `main` gains a commit before `mix lagrange.land` runs
- **THEN** the land tree holds that commit, each gate ran once, and the push command is printed

#### Scenario: main moved during the gates {#coding-loop/FR-251/S2}
- **WHEN** `origin`'s `main` gains a commit while the gates run and it merges cleanly
- **THEN** the tree holds that commit, both gates ran a second time there, and the push command is printed

#### Scenario: main keeps moving {#coding-loop/FR-251/S3}
- **WHEN** `origin`'s `main` gains a commit during each of two gate rounds
- **THEN** the command fails naming the merge of `origin/main` into the tree as the fix, and prints no push

#### Scenario: main conflicts with the tree {#coding-loop/FR-251/S4}
- **WHEN** `origin/main` conflicts with the tree
- **THEN** the merge is aborted, the command fails naming the conflicting paths, and no gate runs

### Requirement: `coding-loop/FR-247` - a coder turn loads only the tools a coder calls

The runner SHALL start every coder turn with `--tools` set to
`Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop`, so the agent CLI
loads no other tool schema. The role prompt's `Tools:` line SHALL list the
same tools, and the reviewer request SHALL read its list from the same
module as the coder's.

#### Scenario: the coder's CLI arguments carry the allow-list {#coding-loop/FR-247/S1}
- **GIVEN** a change with one task and a scripted agent
- **WHEN** the runner starts the coder turn and the request becomes CLI arguments
- **THEN** the arguments hold `--tools` followed by `Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop`, and the prompt's `Tools:` line names the same tools

#### Scenario: the reviewer's list is the role prompt's {#coding-loop/FR-247/S2}
- **GIVEN** the reviewer role
- **WHEN** its tool list is read from `Reviewer` and from the role prompt
- **THEN** both are `Read,Grep,Glob`

### Requirement: `coding-loop/FR-260` - one proof of a base commit per machine

When the preflight of `coding-loop/FR-021` would run the finish gate on a base commit that `coding-loop/FR-239` does not find proven, it SHALL first look for another prover of that commit on the machine: a file named by the commit under the host profile's `root`, held by a live owner, or the green proof's record `lagrange-green-proving` in the base remote's mirror naming the commit and a live process. The base remote is the remote a remote branch names, else the configured remote of a local branch, else `origin`. While one exists the preflight SHALL wait and SHALL NOT run the finish gate. When the prover ends, the preflight SHALL return no reasons when the base is proven, the prover's red reason when it recorded one, and SHALL become the prover itself only when neither holds. A prover SHALL hold its file for the length of its proof, record a pass in the checkout's finish gate ledger, record a red reason beside its file, and free the file when it ends; a file whose owner is gone SHALL hold nothing. `lagrange-green` SHALL write the commit and its process id to `lagrange-green-proving` while a proof runs and remove it once the verdict is recorded. The watch SHALL start no code loop while the commit it starts from has a prover, and SHALL record each change it holds with a reason naming the prover. Of the lines it would start in one tick from one unproven commit it SHALL start one, and SHALL record the changes of the others as waiting with a reason naming that line.

#### Scenario: a base another loop is proving {#coding-loop/FR-260/S1}
- **GIVEN** a base commit whose file under the profile's root names a live owner, which then records a pass in the checkout's ledger and frees the file
- **WHEN** a second loop's preflight runs on that base
- **THEN** it prints that the base is being proved, does not call the finish gate, and returns no reasons once the file is freed

#### Scenario: a base the green proof is proving {#coding-loop/FR-260/S2}
- **GIVEN** a checkout whose base remote is a local mirror holding `lagrange-green-proving` that names the base commit and a live process
- **WHEN** the preflight runs, and the mirror's `green` then moves to the base and the record is removed
- **THEN** the finish gate is not called and the preflight returns no reasons, for the base `origin/main` and for the bare branch `main` alike; had `lagrange-green-failed` named the base instead, it returns one reason naming the base as red and the marker's text

#### Scenario: a prover that died holds nothing {#coding-loop/FR-260/S3}
- **GIVEN** a base commit whose file under the profile's root names an owner that is gone
- **WHEN** the preflight runs
- **THEN** it calls the finish gate on the base, and the file is gone after it

#### Scenario: a verdict is shared {#coding-loop/FR-260/S4}
- **GIVEN** an unproven base
- **WHEN** the preflight proves it green, and another preflight waits on a prover that records a red reason
- **THEN** the checkout's finish gate ledger records the pass, so `Gatehouse.Gates.passed?/3` holds at the base, and the waiting preflight returns the prover's reason without calling the finish gate

#### Scenario: the watch holds starts while the base is proved {#coding-loop/FR-260/S5}
- **GIVEN** an approved, planned change and a base commit with a live prover
- **WHEN** the watch reads the base
- **THEN** it starts no loop and records the change as waiting with a reason naming the prover; once the prover is gone it starts the loop

#### Scenario: one start per unproven commit in a tick {#coding-loop/FR-260/S7}
- **GIVEN** two approved, planned changes that start from one unproven commit with no prover
- **WHEN** the watch reads the base
- **THEN** it starts the first change's line and records the second as waiting with a reason naming that line; with the commit at `origin/green` it starts both

#### Scenario: the green proof names what it proves {#coding-loop/FR-260/S6}
- **GIVEN** a mirror whose main tip has no verdict
- **WHEN** `lagrange-green` proves it
- **THEN** while the proof runs `lagrange-green-proving` holds the tip and the script's process id, and after the verdict the file is gone

### Requirement: `coding-loop/FR-261` - a loop on main starts from green

When a loop starts with no base given, or with the base `main` or `origin/main`, and the checkout has `refs/remotes/origin/green` whose `openspec/changes/<change>` is the same as on that base for every change the loop runs, the runner SHALL cut the loop's branches from `origin/green` and SHALL run the preflight of `coding-loop/FR-021` on `origin/green`, so `coding-loop/FR-239` finds it proven and no loop proves main itself. While a loop started from `origin/green`, the merge of a moved base before a turn (`coding-loop/FR-253`) SHALL merge `origin/green`, not the base, so a coder works only on proven commits; the base comes in when the loop lands, which rebases onto it and grades the result. The loop SHALL land on and diff against the base as before. A base given other than `main` or `origin/main`, a checkout without `origin/green`, or a change that differs on `origin/green` SHALL leave the base as given.

#### Scenario: a loop on main starts from green {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, and another with the base `main`
- **THEN** each prints that `origin/green` is already proven by green and calls no finish gate in its preflight; given the base as the commit of `main`, or with the change edited on `main` only, the preflight calls the finish gate

#### Scenario: a loop from green brings green, not main {#coding-loop/FR-261/S2}
- **GIVEN** a loop of two tasks started from `origin/green` while `main` is ahead of it
- **WHEN** a commit lands on `main` during the first task, and in a second run `origin/green` also moves to it
- **THEN** the second task's turn sees neither commit of `main` and no base merge is recorded; in the second run it sees both, and the base merge names `origin/green`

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

### Requirement: `coding-loop/FR-267` - a task commit passes the test-integrity guard

`mix gatehouse.openspec.task_commit` SHALL run the `test_integrity` step as an
agent before it commits, and SHALL refuse, with the step's message and
nothing committed, when the step fails.

#### Scenario: a task commit that deletes assertions is refused {#coding-loop/FR-267/S1}
- **GIVEN** a staged diff that removes assertion lines from a test file and changes no more than the hook's rule allows
- **WHEN** `task_commit` runs
- **THEN** it exits non-zero with the `test_integrity` message and `HEAD` is unchanged

### Requirement: `coding-loop/FR-271` - a waiting change's item names the root cause it waits on

The watch SHALL give each approved change it does not start a waiting
reason that names why the blocker is still unmet. For a dependency that
is unmet only because requirement ids or modules the change cites have
not landed (`verification/FR-1293`), the reason SHALL name each such id
or module and the open task of the dependency that names it. For a
dependency that is a draft, it SHALL say that. For a dependency that
itself waits, it SHALL name that dependency's own cause. An approved
change whose code loop ended failed or stalled, and which the watch does
not start again, SHALL wait with a reason that names the loop, its
outcome and when it ended. It SHALL NOT drop out of the waiting list.

#### Scenario: a dependency finished but not archived {#coding-loop/FR-271/S1}
- **GIVEN** approved change B that depends on approved change A, and A has every task ticked and is not archived
- **WHEN** the watch ticks
- **THEN** B starts, and no `wait` item names B

#### Scenario: a chain names the first cause {#coding-loop/FR-271/S2}
- **GIVEN** approved C that depends on approved B, which depends on draft A
- **WHEN** the watch ticks
- **THEN** C's reason names B and that B waits on A, a draft

#### Scenario: a failed loop's change stays in the list {#coding-loop/FR-271/S3}
- **GIVEN** approved change D whose only code loop ended `failed`
- **WHEN** the watch ticks
- **THEN** D starts no loop, and D's open `wait` item names that loop's id, the outcome `failed` and its end time

#### Scenario: a cited requirement that has not landed {#coding-loop/FR-271/S4}
- **GIVEN** approved B depending on approved A, B's tasks naming requirement R that A's delta adds, and A's task 2.1 naming R still open
- **WHEN** the watch ticks
- **THEN** B's open `wait` item names A, R and task 2.1

### Requirement: `coding-loop/FR-257` — a landed lane is removed in one command

`mix gatehouse.lane.done NAME [--branch BRANCH]` SHALL remove the
worktree `mix gatehouse.lane.new NAME` made and its branch (`lane/NAME`
unless `--branch` names another) only when the branch is an ancestor of
the local `origin/main`. Otherwise it SHALL name the branch's commits
`origin/main` lacks and remove nothing. A worktree with uncommitted files
SHALL be kept.

#### Scenario: a merged lane is removed {#coding-loop/FR-257/S1}
- **WHEN** `lane/one` is an ancestor of `origin/main` and the command runs for `one`
- **THEN** its worktree and branch are gone and other lanes are untouched

#### Scenario: an unmerged lane is refused {#coding-loop/FR-257/S2}
- **WHEN** `lane/two` has a commit `origin/main` lacks and the command runs for `two`
- **THEN** it fails naming that commit, and the worktree and branch remain

### Requirement: `coding-loop/FR-348` - the runner picks a change's next task by affinity within its dependency order

Under `batch_rule: :affinity` the run order of `coding-loop/FR-002` and
`coding-loop/FR-051` SHALL be a topological order of each change's open
tasks, built at each task boundary: a task SHALL be ready when every
task it depends on is closed or skipped by the loop, and a task SHALL
depend on every earlier task its `{after: ID ...}` marker names or its
text names by number, every earlier task that shares a path with it, and
every earlier task when either of the two has an empty write set. While a session is open the
runner SHALL take, among the ready tasks of the session's change that
pass the join test of `coding-loop/FR-347`, the one with the highest
affinity to the batch, the earlier in `tasks.md` on a tie; when none
passes, the session SHALL end at the boundary and the next session SHALL
start with the first ready task in `tasks.md` order. The `turn` event of a
task that ran before an earlier open task SHALL name those tasks, and
`mix lagrange.loop run --dry-run` SHALL print its sessions in the order
the runner takes them. Under `:overlap` no task SHALL run before an
earlier open task of its change.

#### Scenario: a later task joins ahead of an unrelated one {#coding-loop/FR-348/S1}
- **GIVEN** `batch_rule: :affinity`, tasks 1.1 and 1.3 naming paths in `packages/lagrange_loop/lib/lagrange/loop/` and 1.2 a path in `packages/gatehouse/lib/gatehouse/`, no marker and no shared path
- **WHEN** the loop runs the change
- **THEN** one session runs 1.1 and then 1.3, a second runs 1.2, and the `turn` event of 1.3 names 1.2

#### Scenario: a marked dependency holds the order {#coding-loop/FR-348/S2}
- **GIVEN** the tasks of S1 with 1.3 marked `{after: 1.2}`
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts, and no `turn` event names a task it ran ahead of

#### Scenario: a shared path is a dependency {#coding-loop/FR-348/S3}
- **GIVEN** tasks 1.1 naming `packages/lagrange_loop/lib/lagrange/loop/batch.ex`, 1.2 naming `packages/gatehouse/lib/gatehouse/run.ex` and `packages/lagrange_loop/lib/lagrange/loop/plan.ex`, and 1.3 naming `packages/lagrange_loop/lib/lagrange/loop/plan.ex`
- **WHEN** the loop runs the change
- **THEN** 1.3 starts after 1.2 closed

#### Scenario: an empty write set is a barrier {#coding-loop/FR-348/S4}
- **GIVEN** tasks 1.1 and 1.4 naming paths in `packages/lagrange_loop/lib/lagrange/loop/`, 1.2 a path in `packages/gatehouse/lib/gatehouse/`, and 1.3 whose write set is empty
- **WHEN** the loop runs the change
- **THEN** 1.4 starts after 1.2 and 1.3 closed

#### Scenario: the dry-run plan shows the same order {#coding-loop/FR-348/S5}
- **GIVEN** the tasks of S1
- **WHEN** a person runs `mix lagrange.loop run --dry-run` under `batch_rule: :affinity` and again under `:overlap`
- **THEN** the first prints session 1 with 1.1 and 1.3 and session 2 with 1.2, and the second prints three sessions in `tasks.md` order

#### Scenario: a task that names an earlier one {#coding-loop/FR-348/S6}
- **GIVEN** the tasks of S1 with 1.3's text reading "extend the function task 1.2 adds"
- **WHEN** the loop runs the change
- **THEN** 1.2 closes before 1.3 starts

### Requirement: `coding-loop/FR-282` - every end of a task counts, and a change that spends without closing a task is held

The stream breaker SHALL count each task run once in its window, SHALL
count every verdict and harness fault besides converged tasks, and SHALL
read a change without `stream:` as its own stream. When the turns of a
change spent more than `change_spend` (default 3) times
`session_tokens` in input, cache-creation and output tokens since its
last closed task, landing or the last lift of its hold, the loop SHALL
place the hold `change:<id>`, open one alert, and start no turn of the
change until `mix lagrange.loop resume --change NAME` lifts it.

#### Scenario: ten parks of one task in ten runs {#coding-loop/FR-282/S1}
- **GIVEN** a change without `stream:` whose task `plan` parked in ten task runs
- **WHEN** the watch ticks
- **THEN** the change's stream is held naming its parked share

#### Scenario: a change over its spend {#coding-loop/FR-282/S2}
- **GIVEN** `session_tokens: 220000` and turns of change C that spent 700000 fresh tokens since its last closed task
- **WHEN** the watch ticks and a loop of C reaches its next turn
- **THEN** the hold `change:C` stands with one alert naming 700000 and 660000, the tick does not start C, and the loop parks C's task without a turn

### Requirement: `coding-loop/FR-284` - a reviewer turn runs under the coder's guards

A reviewer turn SHALL halt a call at `session_tokens`, SHALL take the
machine's turn slot, SHALL be recorded as a `turn` event with role
`reviewer`, and SHALL NOT be asked again after a harness error.

#### Scenario: a reviewer turn {#coding-loop/FR-284/S1}
- **GIVEN** a reviewer whose first turn fails with a harness error
- **WHEN** the finish reviews the change
- **THEN** one reviewer turn ran, with the machine slot and a budget halt, and the review is `unknown` naming the error

#### Scenario: a reviewer turn is recorded {#coding-loop/FR-284/S2}
- **GIVEN** a reviewer that passes the change in one turn
- **WHEN** the finish reviews the change
- **THEN** a `turn` event with role `reviewer` holds the turn's tokens

### Requirement: `coding-loop/FR-285` - a session's total spend is bounded

A turn SHALL halt once the contexts of its session's calls sum to
`session_spend` (default 20) times `session_tokens`, and the task SHALL
park `blocked` with an ask that names the total and the cap.

#### Scenario: a session over its total {#coding-loop/FR-285/S1}
- **GIVEN** `session_tokens: 100000` and `session_spend: 2`
- **WHEN** a turn's calls of 90000 tokens each sum past 200000
- **THEN** the turn halts at its third call and the run parks blocked naming the total and 200000

### Requirement: `coding-loop/FR-269` — the loop archives a change that arrives finished

When a code loop starts on an open change whose `tasks.md` holds at least
one task and every task ticked, the runner SHALL NOT start a coder, run the
radius's `finish:` commands or a reviewer for it. It SHALL park the change
with an inbox item naming each reason `Gatehouse.OpenSpec.ArchiveReady`
gives, when it gives one. Otherwise it SHALL archive the change in one
runner commit and land it on the base (`coding-loop/FR-032`), sending a
refused archive or a red landing gate to a repair run as
`coding-loop/FR-020` does.

The watch SHALL start such a change when it is approved, even after a code
loop of it ran, at most once per base commit, and SHALL leave it waiting
while an open person item of the inbox names it. A `critical` change with
every task ticked SHALL NOT be started by the watch; it SHALL wait with a
person item naming `mix lagrange.loop run CHANGE`.

#### Scenario: a change ticked on the base is archived and lands without a coder {#coding-loop/FR-269/S1}
- **GIVEN** a base holding an approved change whose every task is ticked and whose code is on the base
- **WHEN** a code loop runs the change
- **THEN** no coder or reviewer session starts, the base holds an archive commit and a merge commit naming the change, the change is under `openspec/changes/archive/`, and the loop's log holds `archived` and `landed` for it

#### Scenario: a reason against the archive parks the change with it {#coding-loop/FR-269/S2}
- **GIVEN** a change of S1 with an SCR that has no decision
- **WHEN** a code loop runs the change
- **THEN** the base is unchanged and an open person item names the change and the undecided SCR

#### Scenario: a red landing gate on the archived tree goes to a repair, then lands {#coding-loop/FR-269/S3}
- **GIVEN** a change of S1 whose `finish_gate` fails on the archived tree and passes after one coder run
- **WHEN** a code loop runs the change
- **THEN** one repair task `finish-1` runs with the gate's findings, and the change lands after it

#### Scenario: the watch starts a finished change again on a new base commit {#coding-loop/FR-269/S4}
- **GIVEN** an approved change with every task ticked, a code loop of it that ran at an earlier base commit, and no open person item naming it
- **WHEN** the start rule decides at a new base commit
- **THEN** the change starts; at a base commit where a code loop of it already started, or while a person item names it, it waits with the reason

#### Scenario: a finished critical change waits on a person {#coding-loop/FR-269/S5}
- **GIVEN** an approved `critical` change with every task ticked
- **WHEN** the watch ticks
- **THEN** the change does not start and an open person item names it and `mix lagrange.loop run`

### Requirement: `coding-loop/FR-270` — a product's archive steps run on the archived tree

The runner SHALL run each command `loop: [archive:]` lists, in order, in
the change's worktree after `openspec archive` and the lock and before the
archive commit, in every finish that archives. A command that exits
non-zero SHALL undo the archive and SHALL be a finding naming the command,
its exit status and its output's tail, handled as a refused archive. A
repair task opened by an archive or landing finding SHALL state that the
change's directory moved under `openspec/changes/archive/`.

#### Scenario: archive steps run before the archive commit {#coding-loop/FR-270/S1}
- **GIVEN** `loop: [archive: [CMD]]` where CMD writes the list of files under `openspec/changes/archive/` to a file outside the worktree
- **WHEN** the runner archives a change
- **THEN** the file names the archived change's directory, and the archive commit is the worktree's head after it

#### Scenario: a failing archive step undoes the archive and goes to a repair {#coding-loop/FR-270/S2}
- **GIVEN** an archive step that exits 3 printing `contract test failed`
- **WHEN** the runner archives a change
- **THEN** the worktree holds the open change and no archive commit, and repair task `finish-1` names the command, exit status 3 and `contract test failed`

#### Scenario: a contract test broken by the move reaches the coder with the move named {#coding-loop/FR-270/S3}
- **GIVEN** a change whose `contract/a_test.exs` reads a file by a path relative to its own directory, and a `finish_gate` that runs the change's contract tests from where they are
- **WHEN** the runner archives and lands the change
- **THEN** the base does not move, and the repair task's prompt holds the gate's finding and the archived directory's path

### Requirement: `coding-loop/FR-313` - copies of one ask are one inbox entry and one answer

`Inbox.entries/2`, and so `mix lagrange.loop inbox`, SHALL list the
waiting runs of one change and task whose asks share a shape, ids and
numbers aside as in `coding-loop/FR-286`, as one entry: the newest run's
ask and evidence, the count of runs and the short ids of the others.
Runs of other tasks or other ask shapes SHALL stay separate entries. An
answer to any run of such a group (`mix lagrange.loop answer RUN TEXT`)
SHALL resume that run and SHALL withdraw each other run of the group by
`coding-loop/FR-248`, with the ask `withdrawn: answered through RUN` and
a `skipped` event, so no run of the group stays waiting.

#### Scenario: copies list once {#coding-loop/FR-313/S1}
- **GIVEN** three waiting plan runs of change C, task `plan`, whose asks differ only in a token count and a run id, and one waiting run of C with another ask
- **WHEN** `Inbox.entries/2` runs
- **THEN** it returns two entries for C: one naming 3 runs with the newest run's log as evidence and the other two ids, and one for the other ask

#### Scenario: one answer settles the copies {#coding-loop/FR-313/S2}
- **GIVEN** the group of three runs of `coding-loop/FR-313/S1` and a waiting run of another change with the same ask
- **WHEN** the oldest run of the group is answered "split"
- **THEN** that run is answered, the other two have the ask `withdrawn: answered through <its id>` and one `skipped` event each, the group has no entry, and the other change's run still waits

#### Scenario: other tasks stay apart {#coding-loop/FR-313/S3}
- **GIVEN** two waiting runs of change C with the same ask shape, one for task 1.1 and one for task 1.2
- **WHEN** `Inbox.entries/2` runs and the run of task 1.1 is answered
- **THEN** there are two entries, and the run of task 1.2 still waits

### Requirement: `coding-loop/FR-395` - `stop` ends one loop's running run and keeps its work

`mix lagrange.loop stop --loop ID [--by orchestrator] [--reason TEXT] [--release]`
SHALL, for the live loop of this repository whose id starts with `ID`
(an `ID` that matches no live loop or more than one SHALL exit 1 and
change nothing), do these in order:
- stop the loop's unit (the `owner` of the loop) with the init system's
  stop, so the run's agent process ends;
- leave the run's worktree and every commit on the run's branch in
  place, and run no `git worktree remove`, `git reset`, `git clean` and
  no `git branch -D`;
- finish the run `parked` and the loop `stopped`, naming `--reason` (and
  `--by`, default `person`) on the loop's `loop_ended` event;
- record one `intervention` event with the command `stop` (`coding-loop/FR-275`
  counts it).

Without `--release` the watch's claim on each of the loop's changes
SHALL stay held. With `--release` the command SHALL then drop that claim
as `release` does for a claim of the loop host (`coding-loop/FR-273`
names the same claim), so another checkout or the loop host may take
the change. When the unit does not stop, the command SHALL exit 1 and
record nothing. Only an open run of that loop is touched; no other loop
changes.

#### Scenario: a running loop is stopped and its commits stay {#coding-loop/FR-395/S1}
- **GIVEN** a live loop whose run branch holds two task commits and whose unit is active
- **WHEN** `mix lagrange.loop stop --loop <id> --by orchestrator --reason "worked locally"` runs
- **THEN** it exits 0, the unit is inactive, the loop's outcome is `stopped` with the reason on its `loop_ended` event, the branch still holds both commits and the worktree exists, and one `intervention` event with the command `stop` is recorded

#### Scenario: the claim stays by default {#coding-loop/FR-395/S2}
- **GIVEN** the live loop of S1 and the loop host's claim on its change
- **WHEN** `stop` runs without `--release`
- **THEN** the claim is still held by the loop host and `status` lists the change as claimed

#### Scenario: `--release` drops the claim {#coding-loop/FR-395/S3}
- **GIVEN** the live loop of S1 and the loop host's claim on its change
- **WHEN** `stop --release` runs
- **THEN** the claim is gone and the branch keeps its commits

#### Scenario: an unknown or ended loop {#coding-loop/FR-395/S4}
- **GIVEN** a loop already finished `converged`, and an id prefix that matches no loop
- **WHEN** `stop` runs for each
- **THEN** both exit 1 with a message naming what was not found or already ended, no unit is stopped and no event is recorded

#### Scenario: a unit that will not stop {#coding-loop/FR-395/S5}
- **GIVEN** a live loop whose unit stays active after the stop
- **WHEN** `stop` runs
- **THEN** it exits 1 naming the unit, the loop's outcome is unchanged, no `intervention` event is recorded and the claim is not dropped even with `--release`

### Requirement: `coding-loop/FR-396` - `stop --hold` keeps the loop off a change worked outside it

`mix lagrange.loop stop --loop ID --hold CHANGE` SHALL do what `stop`
does and then place the hold `change:CHANGE` for the repository, with
the reason `stop --hold: CHANGE is worked outside the loop` followed by
`--reason` when given, by `--by`. While the hold is active the watch
SHALL claim and start nothing for CHANGE, SHALL list CHANGE in `status`
as held with who placed the hold, why and that
`mix lagrange.loop resume --change CHANGE` lifts it, and
`mix lagrange.loop run CHANGE` SHALL still start it
(`coding-loop/FR-233` states the same for its hold). Only
`resume --change CHANGE` SHALL lift the hold (`coding-loop/FR-282`);
the generic `resume` SHALL NOT. `--hold` SHALL combine with `--release`:
the claim is dropped and the hold keeps the watch off. A `--hold` that
names a change the stopped loop does not run SHALL be refused before
anything is stopped.

#### Scenario: the watch stays off the held change {#coding-loop/FR-396/S1}
- **GIVEN** a live loop on change C stopped with `--hold C --release`, and C approved and startable
- **WHEN** the watch ticks twice
- **THEN** it starts no loop for C and no claim on C is taken, and `status` lists C as held with `resume --change C` as what lifts it

#### Scenario: `resume --change` hands the change back {#coding-loop/FR-396/S2}
- **GIVEN** the hold of S1
- **WHEN** `mix lagrange.loop resume --change C` runs and the watch ticks
- **THEN** the hold is lifted, one `intervention` event with the command `resume` is recorded and the watch starts C

#### Scenario: a change the loop does not run {#coding-loop/FR-396/S3}
- **GIVEN** a live loop on change C
- **WHEN** `stop --loop <id> --hold OTHER` runs
- **THEN** it exits 1 naming OTHER, the unit is still active and no hold exists

### Requirement: `coding-loop/FR-397` - a stopped loop is not an orphan and is not retried

A loop finished `stopped` SHALL NOT be read by the watch as a loop whose
unit failed (`coding-loop/FR-273`): the watch SHALL record no `orphaned`
event for it, open no item for it, and start the change again from its
branch only when the change is not held and its claim is free. The
loop's outcome SHALL be one of `converged`, `waiting`, `stalled`,
`refused`, `failed` or `stopped`. `log LOOP` and `status` SHALL print
`stopped` with the `--by` and the reason, and `metrics` SHALL count the
`stop` as a manual intervention of its day.

#### Scenario: no orphan and no retry for a stopped loop {#coding-loop/FR-397/S1}
- **GIVEN** a loop stopped with `--hold C` whose unit is no longer active, and `unit_retries` of 1
- **WHEN** the watch ticks
- **THEN** no `orphaned` event and no inbox item exist for the loop and no run of C starts

#### Scenario: the log and the metrics show the stop {#coding-loop/FR-397/S2}
- **GIVEN** a loop stopped by the orchestrator with the reason `worked locally`
- **WHEN** `log <id>` and `metrics --days 1 --json` run
- **THEN** the log prints `stopped`, `orchestrator` and `worked locally`, and the day counts the intervention and is not `unattended`

### Requirement: `coding-loop/FR-436` - `pause --change` holds one change and leaves the others running

`mix lagrange.loop pause --change NAME [--by orchestrator] [--reason TEXT]`
SHALL place the hold `change:NAME` for the repository, by `--by`
(default `person`), with the reason `paused: ` followed by `--reason`
(default `paused`), and the lift `resume --change NAME`. While it is
active the watch SHALL claim and start nothing for NAME
(`coding-loop/FR-396` states the same of the hold `stop --hold` places).
Then, for each live code loop of the repository whose changes include
NAME, the command SHALL stop that loop as `stop --loop ID --release`
does (`coding-loop/FR-395`): its unit stops, its worktree and commits
stay, it finishes `stopped` with the `--by` and the reason, and the loop
host's claim on each of its changes is dropped. A loop whose line holds
other changes than NAME is stopped as a whole, and those other changes
are released unheld, so the watch may start them again. No loop that
does not run NAME SHALL be stopped, and no other change SHALL be held.
The hold is placed before any unit is stopped; when a unit does not stop
the command SHALL exit 1 naming the unit, keep the hold, and leave that
loop's outcome and claim as they were. `resume --change NAME` SHALL lift
the hold (`coding-loop/FR-282`); the generic `pause` and `resume` SHALL
neither place nor lift it. `status` SHALL list each change hold as
`change:NAME` with who set it, why and `resume --change NAME`.

#### Scenario: one change is held and stopped, another keeps running {#coding-loop/FR-436/S1}
- **GIVEN** a live loop on change C and a live loop on change D, each in its own active unit, with the loop host's claims on C and D
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --reason "worked locally"` runs
- **THEN** it exits 0, C's unit is inactive and its loop is `stopped` with its branch and worktree kept, the claim on C is gone, D's unit is still active and its loop and claim are unchanged, and `status` lists `change:C` set by `orchestrator` with `worked locally` and `resume --change C`

#### Scenario: a held change with no loop is not started and `resume --change` hands it back {#coding-loop/FR-436/S2}
- **GIVEN** changes C and D approved and startable and no live loop
- **WHEN** `pause --change C` runs, the watch ticks, then `resume --change C` runs and the watch ticks again
- **THEN** the first tick starts D and not C, and the second starts C

#### Scenario: a unit that will not stop keeps the hold {#coding-loop/FR-436/S3}
- **GIVEN** a live loop on change C whose unit stays active after the stop
- **WHEN** `pause --change C` runs
- **THEN** it exits 1 naming the unit, the hold `change:C` is active, the loop's outcome is unchanged and the claim on C is still held

#### Scenario: the generic resume leaves a change hold {#coding-loop/FR-436/S4}
- **GIVEN** the hold `pause --change C` placed
- **WHEN** `mix lagrange.loop resume` runs
- **THEN** the hold `change:C` is still active

### Requirement: `coding-loop/FR-437` - each subcommand refuses a switch it does not take

Each `mix lagrange.loop` subcommand SHALL accept only its own switches.
A switch the subcommand does not take, misspelled or belonging to another
subcommand, SHALL make the command exit 1 before it reads or writes
anything, with a message naming the switch, the subcommand and the
switches the subcommand takes (or that it takes none). A switch whose
value has the wrong type SHALL be refused the same way. This holds for
every subcommand the usage text lists.

#### Scenario: a misspelled switch acts on nothing {#coding-loop/FR-437/S1}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --chnage C` runs
- **THEN** it exits 1 with a message naming `--chnage`, `pause` and `--change`, and no hold and no `intervention` event exist

#### Scenario: a switch of another subcommand is refused {#coding-loop/FR-437/S2}
- **GIVEN** any repository
- **WHEN** `mix lagrange.loop inbox --json` runs, and `mix lagrange.loop pause --once` runs
- **THEN** each exits 1 naming its switch, and the message for `inbox` says it takes no switch

### Requirement: `coding-loop/FR-438` - `pause` and `resume` record who acted

`--by` SHALL take `person` or `orchestrator` on every subcommand that
accepts it; any other value SHALL be refused with exit 1 naming the
value. `pause` and `resume`, with or without `--change`, `--staging`,
`--unprioritized` or `--stream`, SHALL record the `--by` (default
`person`): `pause` as the hold's `by`, `resume` as the lifted hold's
`lifted_by`, and both on their `intervention` event as `by`. `status`
SHALL show the hold's `by` and `log --person` SHALL list the act as
before (`coding-loop/FR-197`).

#### Scenario: the orchestrator pauses and resumes {#coding-loop/FR-438/S1}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --by orchestrator --reason "deploy window"` runs, then `mix lagrange.loop resume --by orchestrator`
- **THEN** the hold `all` was placed `by` `orchestrator` and lifted with `lifted_by` `orchestrator`, `status` showed `set by orchestrator` while it stood, and both `intervention` events carry `by` `orchestrator`

#### Scenario: an unknown actor is refused {#coding-loop/FR-438/S2}
- **GIVEN** a repository with no hold
- **WHEN** `mix lagrange.loop pause --by robot` runs
- **THEN** it exits 1 naming `robot`, and no hold and no `intervention` event exist

### Requirement: `coding-loop/FR-522` - the repositories of one loop database share its limit

When the loops of several repositories share one loop database, the watch of
a repository with a startable change SHALL NOT wait on the machine's limit
(`coding-loop/FR-012`) while that repository runs fewer loops than its share,
the limit divided by the number of repositories with a running loop or a
startable change, rounded down and at least 1. A repository at or over its
share SHALL start nothing while another repository is under its share and
waits; otherwise a free slot SHALL go to the first watch that asks. The wait
line SHALL name the share and the loops each repository holds. No running loop
SHALL be stopped.

#### Scenario: a starved repository takes the next slot {#coding-loop/FR-522/S1}
- **GIVEN** a limit of 8, repository A running 8 loops with more startable, and repository B with one startable change and none running
- **WHEN** a loop of A ends and both watches tick
- **THEN** B starts its change and A starts nothing

#### Scenario: an idle repository leaves its share to the other {#coding-loop/FR-522/S2}
- **GIVEN** a limit of 8, repository A with 10 startable changes, and repository B with none running and none startable
- **WHEN** A's watch ticks
- **THEN** A starts 8 loops

#### Scenario: the wait names the share {#coding-loop/FR-522/S3}
- **GIVEN** the state of S1 before a loop of A ends
- **WHEN** B's watch ticks
- **THEN** B's wait line reads that its share is 4 of 8 and A holds 8

### Requirement: `coding-loop/FR-523` - the load is read net of steal, holds no turn, and a host may set the bound

The machine's reading (`Lagrange.Loop.HostProfile.reading/0`) SHALL carry the
steal share: the share of CPU time in the steal column of `/proc/stat` since
the previous reading. A host without a steal column SHALL read steal 0. The
load SHALL hold no turn (`coding-loop/FR-1922`). `load_per_core` SHALL be one
of the keys a host profile may replace (`coding-loop/FR-140`); it bounds no
turn and stays the default of the gate's route floor (`coding-loop/FR-723`).

#### Scenario: stolen time does not hold a turn {#coding-loop/FR-523/S1}
- **GIVEN** 16 cores, load 30, steal 0.4 and one running turn
- **WHEN** the loop ticks
- **THEN** a turn starts and status shows no load wait; the steal read between two `/proc/stat` samples is the stolen share of the CPU time, and 0 without a steal column

#### Scenario: the host profile sets the bound {#coding-loop/FR-523/S2}
- **GIVEN** a repository with `load_per_core: 2.0` and a host profile with `load_per_core: 3.0`
- **WHEN** the loop reads its config on that host
- **THEN** the config holds `load_per_core` 3.0, from the profile

### Requirement: `coding-loop/FR-524` - a red only a person can clear parks the task at once with one ask

When a check's blocking findings are all owned by a person
(`gates/FR-035`), the runner SHALL park the task before any further coder
turn, with no repair counted, and SHALL open one inbox item addressed to
the person that names the step, the finding's message with its measured
value, and the step's fix command, keyed by the change and the step so a
second park on the same step opens no second item. When a check holds
both agent-owned and person-owned findings, the coder's prompt SHALL
carry only the agent-owned ones. The watch SHALL NOT start the task again
while that item is open and neither the run's base nor the task's tree has
moved.

#### Scenario: a memory baseline red parks before a turn {#coding-loop/FR-524/S1}
- **GIVEN** a task whose start check fails only on step `registries`, a person-owned finding `registries peaked at 197 MB against its baseline of 17 MB` with fix `mix gatehouse.memory --write`
- **WHEN** the runner starts the task
- **THEN** no coder turn runs, the run is `waiting`, its repair count is 0, and one open inbox item addressed to the person names `registries`, `197 MB`, `17 MB` and `mix gatehouse.memory --write`

#### Scenario: the same red after a turn {#coding-loop/FR-524/S2}
- **GIVEN** a task whose start check passed and whose coder's turn leaves a tree that fails only on that person-owned `registries` finding
- **WHEN** the runner judges the turn
- **THEN** the task parks with the same one ask and no repair prompt is sent

#### Scenario: a second park on the same step {#coding-loop/FR-524/S3}
- **GIVEN** an open item for change C and step `registries`
- **WHEN** another task of C parks on a person-owned `registries` finding
- **THEN** C still holds exactly one open item for `registries`

#### Scenario: mixed owners {#coding-loop/FR-524/S4}
- **GIVEN** a check with one agent-owned `format` finding and one person-owned `registries` finding
- **WHEN** the runner sends the repair prompt
- **THEN** the prompt names the `format` finding and does not name `registries`

#### Scenario: the watch waits for the person {#coding-loop/FR-524/S5}
- **GIVEN** a task parked on a person-owned red with its item open, and an unmoved base and tree
- **WHEN** the watch ticks twice
- **THEN** it starts no loop for the change, and after the base moves it starts one

### Requirement: `coding-loop/FR-525` - a red the JSON lines do not name is classified before it reaches a coder

When a gate exits non-zero, ends no step `environment` and its JSON lines
name no failing step, the check SHALL take its findings from the gate's
summary line `GATE: N failed, M skipped: STEP, ...`, one agent-owned
finding per named step carrying the message the gate printed under
`STEP failed:`, or `STEP failed` when it printed none. With no summary
line, output showing a compile failure SHALL give one agent-owned finding
of step `compile` with the output's last 20 lines, and any other output
SHALL end the check as environment kind `harness`, which the runner parks
on as on any environment kind (`testing/FR-1059`), naming the log and the
output's last line. No check SHALL carry the finding "named no finding".

#### Scenario: the summary names the step {#coding-loop/FR-525/S1}
- **GIVEN** gate output whose JSON lines all say `passed`, then `registries failed:` followed by `registries peaked at 197 MB against its baseline of 17 MB`, and `precommit: 1 failed, 0 skipped: registries`, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `registries` whose message holds `197 MB`, and no finding of step `gate`

#### Scenario: two steps in the summary {#coding-loop/FR-525/S2}
- **GIVEN** a summary line `precommit: 1 failed, 1 skipped: credo, dialyzer` and no JSON line failing
- **WHEN** the loop parses it
- **THEN** the check holds findings of steps `credo` and `dialyzer`, each with its own message

#### Scenario: a compile failure before any step {#coding-loop/FR-525/S3}
- **GIVEN** output holding `== Compilation error in file lib/a.ex ==` and no JSON line or summary line, with exit 1
- **WHEN** the loop parses it
- **THEN** the check holds one finding of step `compile` whose message holds `lib/a.ex`

#### Scenario: anything else is a harness fault {#coding-loop/FR-525/S4}
- **GIVEN** output `** (Mix) Could not start application gatehouse` with no JSON line, summary line or compile failure, and exit 1
- **WHEN** the runner judges the check after a turn
- **THEN** the check is environment kind `harness` with no finding, the task parks `waiting` with a reason naming the log and that line, and no repair is counted

### Requirement: `coding-loop/FR-526` - a gate is not run again on a tree, base and environment that already hold its red

Each `gate_run` event (`coding-loop/FR-265`) SHALL also record the tree,
the base commit, the environment fingerprint of design D4, the outcome of
`coding-loop/FR-527` and, for a red, its findings. Before it runs a gate
for a change, the runner SHALL look up the newest `gate_run` of that
change and gate on the same tree, base commit and fingerprint, and when it
is red and did not exit 75 SHALL reuse its verdict, recording a
`check_reused` event that names the event it reused, and run no gate. A
task start whose reused red is the one its task's last run stalled on
SHALL park with one ask naming that event's log instead of starting a
coder turn.

#### Scenario: the next task after a park reuses the red {#coding-loop/FR-526/S1}
- **GIVEN** task 1.1 parked after a red check on tree T, base B and fingerprint F
- **WHEN** task 1.2 starts on T, B and F
- **THEN** the gate command is not run, a `check_reused` event names 1.1's `gate_run` event, and 1.2's first prompt holds that check's findings

#### Scenario: a turn that made no edit {#coding-loop/FR-526/S2}
- **GIVEN** a red check on tree T and a coder turn after which the tree is still T
- **WHEN** the runner judges the turn
- **THEN** the gate command is not run again, and the task stalls as `the turn moved no line`

#### Scenario: a changed environment runs the gate {#coding-loop/FR-526/S3}
- **GIVEN** a red `gate_run` on T and B under fingerprint F, and a PATH that now resolves one more executable
- **WHEN** the task starts again on T and B
- **THEN** the fingerprint differs from F and the gate runs

#### Scenario: a capped run is not reused {#coding-loop/FR-526/S4}
- **GIVEN** a `gate_run` on T, B and F that exited 75
- **WHEN** a task starts on T, B and F
- **THEN** the gate runs

#### Scenario: a restart onto the red it stalled on {#coding-loop/FR-526/S5}
- **GIVEN** task 2.1 whose last run stalled on a red `gate_run` on T, B and F
- **WHEN** a new loop starts 2.1 on T, B and F
- **THEN** no gate and no coder turn run, and the task parks with one ask naming that `gate_run`'s log

### Requirement: `coding-loop/FR-527` - the watch reports each day's gate time by outcome and the turns that made no edit

Each `gate_run` event SHALL carry one outcome: `green` for exit 0,
`capped` for exit 75, `harness` for environment kind `harness`,
`red_person` when every blocking finding is person-owned, and `red_agent`
otherwise. Once per UTC day the watch SHALL record one `gate_spend` event
for the day before, per repository, holding per outcome the count of gate
runs and their summed wall time, the count of coder turns with their wall
time, and the count of those turns that made no edit with their wall time.
`mix lagrange.loop status` SHALL print the newest `gate_spend` as one line
that gives each outcome's hours and the share of gate time that was not
green, and the share of turns that made no edit. A `gate_run` with no
outcome SHALL count by its exit: 0 as `green`, 75 as `capped`, any other
as `red_agent`.

#### Scenario: one day's figures {#coding-loop/FR-527/S1}
- **GIVEN** the day before holds `gate_run` events of 2 h `green`, 3 h `red_agent`, 1 h `red_person` and 1 h `capped`, and 4 turns of which 3 made no edit
- **WHEN** the watch's daily pass runs
- **THEN** one `gate_spend` event for that day holds those hours per outcome and turns 4, no edit 3, and `status` prints `71%` of gate time not green and `75%` of turns with no edit

#### Scenario: once per day {#coding-loop/FR-527/S2}
- **WHEN** the watch ticks twice on the same UTC day
- **THEN** one `gate_spend` event exists for the day before

#### Scenario: events from before this change {#coding-loop/FR-527/S3}
- **GIVEN** `gate_run` events with no outcome, exits 0, 1 and 75
- **WHEN** the daily pass runs
- **THEN** they count as `green`, `red_agent` and `capped`

### Requirement: `coding-loop/FR-492` - the watch starts first the changes that the most work waits on

The watch SHALL order the approved changes it may start by priority, then by the number of open changes that wait on each through unmet dependencies (`verification/FR-1293`), directly or transitively, most first, then by change id. A change's priority SHALL be the lowest of its own `priority:` and the `priority:` of every open change that waits on it so, and the start order and the hold of `coding-loop/FR-233` SHALL read that priority. `status` and `brief --orchestrator` SHALL print beside each approved change the number of changes waiting on it and, for an inherited priority, the change it came from.

#### Scenario: the blocker starts first {#coding-loop/FR-492/S1}
- **GIVEN** room for one loop, startable approved changes `a-blocker` and `b-leaf` with no priority, three open changes waiting on `a-blocker` (two of them transitively) and none on `b-leaf`
- **WHEN** the watch decides the starts
- **THEN** it starts `a-blocker` and lists `b-leaf` as waiting on the machine's limit

#### Scenario: a person's priority still leads {#coding-loop/FR-492/S2}
- **GIVEN** room for one loop, startable B with `priority: 1` and nothing waiting on it, and startable A with `priority: 2` and ten changes waiting on it
- **WHEN** the watch decides the starts
- **THEN** it starts B

#### Scenario: the blocker of a prioritized change under the hold {#coding-loop/FR-492/S3}
- **GIVEN** the `unprioritized` hold, approved X with `priority: 1` depending on Y, and Y approved, startable and with no `priority:`
- **WHEN** the watch decides the starts
- **THEN** it starts Y, and `status` shows Y at priority 1 from X

#### Scenario: a met dependency is not counted {#coding-loop/FR-492/S4}
- **GIVEN** startable A, and C depending on A whose cited requirement ids of A have all landed
- **WHEN** the watch decides the starts
- **THEN** C is not counted among the changes waiting on A, and A inherits no priority from C

### Requirement: `coding-loop/FR-493` - `metrics` shows the dependency chains against their ceilings

`mix lagrange.loop metrics` SHALL open with the base's share of changes waiting on a dependency, its longest chain and its changes with every task ticked that are not archived (`verification/FR-1295`), each beside its ceiling where one is set, and `--json` SHALL hold them under `chains`. While the waiting share or the longest chain on the base is above its ceiling, the watch SHALL keep one orchestrator item naming the figure, its ceiling and the first change of the longest chain, and SHALL close it at the first tick that reads both at or under their ceilings.

#### Scenario: the figures open the report {#coding-loop/FR-493/S1}
- **GIVEN** a base whose `--chains` figures are a waiting share of 25%, a longest chain of 2 and 1 finished change, and ceilings of 30% and 3
- **WHEN** `mix lagrange.loop metrics --json` runs
- **THEN** `chains` holds the three figures and the two ceilings, and the text form prints them on its first lines

#### Scenario: an item while the base is above a ceiling {#coding-loop/FR-493/S2}
- **GIVEN** a base whose longest chain is 4, from F to A, against a ceiling of 3
- **WHEN** the watch ticks twice, then the base moves to a tree whose longest chain is 3 and the watch ticks again
- **THEN** after the first two ticks one orchestrator item names the longest chain, 4, the ceiling 3 and F, and after the third tick it is closed

### Requirement: `coding-loop/FR-1972` - no gate, land, finish, prepush or train starts a real agent turn

No gate step of `precommit` or `prepush`, no `mix lagrange.land` or batch
land, no finish of the loop, no host prepush and no train of the land queue
SHALL start a real agent turn or wait on an agent account. A check that needs
a real agent runs only on a person's request or in a test tier the default
test run excludes.

#### Scenario: the gate lists hold no rehearsal step {#coding-loop/FR-1972/S1}
- **GIVEN** Lagrange's gate lists
- **WHEN** the `precommit` and `prepush` steps are listed
- **THEN** no step name holds `rehearsal`

#### Scenario: a land starts no turn {#coding-loop/FR-1972/S2}
- **GIVEN** a land tree with one open change whose `rehearsal.txt` names another lib tree and one with none
- **WHEN** `mix lagrange.land` lands it
- **THEN** it runs no `mix lagrange.loop rehearse`, commits no rehearsal record, and the records stay as they were

#### Scenario: the host prepush derive starts no turn {#coding-loop/FR-1972/S3}
- **GIVEN** a lane with three stale rehearsal records and a stale baseline row
- **WHEN** the host prepush runs its derive phase and passes
- **THEN** no agent CLI turn ran, the records are unchanged, and the records patch holds the baseline drop alone

### Requirement: `coding-loop/FR-246` - a person rehearses a change to the loop's accounting in one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of `packages/lagrange_loop/lib` it ran on, and the status lines
`mix lagrange.loop status` printed for the run. A person runs it; no gate,
land, finish or train runs it (`coding-loop/FR-1972`). A lane hand-back for a
change that ran it SHALL quote the status lines.

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of `packages/lagrange_loop/lib` and a `status` session line with `peak` and `budget`

### Requirement: `coding-loop/FR-351` - one rehearsal turn serves every change a person names on one lib tree

`mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
for every open change whose `rehearsal.txt` records another
`packages/lagrange_loop/lib` tree, and SHALL run one rehearsal turn for
all of them. When the turn converges it SHALL write the same record
(`coding-loop/FR-246`) into the `rehearsal.txt` of each named change;
when it does not, it SHALL write none and SHALL exit non-zero naming each
change.

#### Scenario: three stale changes, one turn {#coding-loop/FR-351/S1}
- **GIVEN** a checkout with three open changes whose `rehearsal.txt` names an older lib tree and a fake agent that converges
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** the agent is started once and all three records name the current lib tree with outcome `converged`

#### Scenario: a turn that does not converge {#coding-loop/FR-351/S2}
- **GIVEN** the checkout of S1 and a fake agent whose turn fails
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** it exits non-zero naming the three changes and no `rehearsal.txt` changes

### Requirement: `coding-loop/FR-403` - every start path takes a change whatever claims its work overlaps

The loop's watch, `mix lagrange.loop claim CHANGE` and the lane start
command SHALL refuse a start only when another holder claims the same
change (`coding-loop/FR-241`). A claim SHALL hold no lock: a change whose
paths, resources or requirements overlap a live claim on another change
SHALL start, and the overlapping work SHALL merge at the serial landing,
which merges main into the branch.

#### Scenario: a second lane on one requirement {#coding-loop/FR-403/S1}
- **GIVEN** a live claim of change A by `lane/a` on host `laptop`, and a change B that modifies the same requirement
- **WHEN** `mix lagrange.loop claim B` runs, or the lane start command claims B
- **THEN** B is claimed

#### Scenario: the watch waits {#coding-loop/FR-403/S2}
- **GIVEN** two approved changes whose contracts modify one resource and whose tasks name one path, and a live claim on a third change that modifies the same requirement
- **WHEN** the watch ticks
- **THEN** both changes start in that tick and neither waits on a lock; the watch waits only for a change another holder claims by name (`coding-loop/FR-241/S1`)

#### Scenario: a lapsed claim does not refuse {#coding-loop/FR-403/S3}
- **GIVEN** A's claim lapsed
- **WHEN** `mix lagrange.loop claim B` runs
- **THEN** B is claimed

### Requirement: `coding-loop/FR-1876` - a launch the account's window cannot hold is deferred

Before a loop turn or a lane starts on an account, `Lagrange.Loop.LaunchWindow` SHALL read the account's remaining 5-hour window from its last reported use (`Lagrange.Loop.LimitHold.uses/0`) and the usage records of its turns in the window, and SHALL compare it with the expected token cost of the launch (the brief's `session_tokens`, else the median of the account's last 10 launches of the same task kind). A launch that does not fit SHALL be deferred until the window's reset with its reason and reset time in the loop's status, or refused with a nonzero exit when the caller asks. A window that cannot be read SHALL NOT defer a launch. A running turn SHALL never be cut.

#### Scenario: a launch past the window waits for the reset {#coding-loop/FR-1876/S1}
- **GIVEN** an account whose last use row reports 0.9 of its window, a brief of 400000 tokens and a window of 1000000 tokens resetting at T
- **WHEN** the launch is asked
- **THEN** no turn starts, the launch is recorded as deferred until T with the reason, and the pass after T starts it

#### Scenario: an unreadable window launches as before {#coding-loop/FR-1876/S2}
- **GIVEN** an account with no use row and no usage record in the last 5 hours
- **WHEN** the launch is asked
- **THEN** the launch starts

### Requirement: `coding-loop/FR-1877` - mechanical work takes sonnet when the window is short

When the briefed model does not fit the remaining window of an account and the task is mechanical (draft, merge, id or doc work), the launch SHALL use sonnet when sonnet's scaled cost fits, and SHALL record the chosen model in the launch record. A task that is not mechanical SHALL be deferred by `coding-loop/FR-1876`.

#### Scenario: a short window moves a mechanical task to sonnet {#coding-loop/FR-1877/S1}
- **GIVEN** a window that holds a sonnet launch but not an opus one, one mechanical and one coding task briefed for opus
- **WHEN** both launches are asked
- **THEN** the mechanical task starts on sonnet with the record naming the model, and the coding task is deferred

### Requirement: `coding-loop/FR-1878` - the operator is told once per window that launches are deferred

The health pass SHALL raise one alert item per account and window, keyed by the account and the window's reset, while a launch is deferred in it, naming the account, the count of deferred launches and the reset. A later deferral in the same window SHALL change the item's count, not open another. The item SHALL resolve when the window resets.

#### Scenario: three deferrals in a window are one alert {#coding-loop/FR-1878/S1}
- **GIVEN** three launches deferred on one account in one window
- **WHEN** the health pass runs twice
- **THEN** one item exists, naming three launches and the reset, and after the reset it resolves

### Requirement: `coding-loop/FR-1952` - a task marked mechanical runs on the mechanical model

A task line of `tasks.md` that carries `{tier: mechanical}` SHALL launch on the model of `loop: [models: [mechanical:]]`, which SHALL default to `"sonnet"`, whatever the account window holds. When its check has failed twice, its next turn SHALL launch on the coder model. The launch record SHALL name the model of each turn. A task without the marker SHALL launch as before, and `coding-loop/FR-1877` SHALL still apply to it.

#### Scenario: a marked task on sonnet {#coding-loop/FR-1952/S1}
- **GIVEN** a change with task 1.1 marked `{tier: mechanical}` and task 1.2 unmarked, and `models: [coder: "opus"]`
- **WHEN** the loop launches both
- **THEN** 1.1's launch record names `sonnet` and 1.2's names `opus`

#### Scenario: two failed checks move it to the coder model {#coding-loop/FR-1952/S2}
- **GIVEN** task 1.1 of S1 whose check fails twice
- **WHEN** the loop launches its third turn
- **THEN** the turn runs on `opus` and the record names both models

### Requirement: `coding-loop/FR-471` - the agent CLI runs with the config dir the loop names and is checked signed in first

The default account of `coding-loop/FR-240`, used when the host profile
names no `accounts:`, SHALL run each turn with `CLAUDE_CONFIG_DIR` set to
`loop: [config_dir:]`, or unset when it names none, so the CLI reads its
default `~/.claude` of the user the loop runs as, never with the value of the process that started the loop, and the
account's limit holds and the loop's skill install SHALL read the same
dir. Before a change's first coder turn, with the checks of
`coding-loop/FR-021`, the loop SHALL run the agent's sign-in check
(`claude auth status --json` for the CLI agent) with the environment of
each account the turn may use. When no account reports signed in
(`loggedIn: true`), the loop SHALL refuse the start with a non-zero exit,
naming each config dir it checked, its status and its sign-in command,
and SHALL park no run and spend no coder turn. An account whose agent
cannot report its sign-in SHALL count as signed in, as
`mix lagrange.loop doctor` prints it unknown.

#### Scenario: a caller's config dir does not leak into the turn {#coding-loop/FR-471/S1}
- **GIVEN** a host profile with no `accounts:`, `loop: [config_dir: "/srv/loop/.claude"]`, and the loop started from a shell with `CLAUDE_CONFIG_DIR=/home/person/.claude-work`
- **WHEN** a coder turn starts
- **THEN** the agent's environment holds `CLAUDE_CONFIG_DIR=/srv/loop/.claude`, and the account's limit hold and skill install read `/srv/loop/.claude`

#### Scenario: the default is the loop user's home {#coding-loop/FR-471/S2}
- **GIVEN** no `config_dir:` and the loop started with `CLAUDE_CONFIG_DIR=/tmp/other` set
- **WHEN** a coder turn starts
- **THEN** the agent's environment unsets `CLAUDE_CONFIG_DIR`, so the CLI reads its own default `.claude` under the loop user's home, and the account's limit hold reads that dir

#### Scenario: a signed-out account refuses the start loudly {#coding-loop/FR-471/S3}
- **GIVEN** the profile of S1 and a scripted agent whose sign-in check reports `loggedIn: false` for `/srv/loop/.claude`
- **WHEN** a person runs a change
- **THEN** the loop exits non-zero naming `/srv/loop/.claude`, `loggedIn: false` and `CLAUDE_CONFIG_DIR=/srv/loop/.claude claude /login`, no coder turn ran, and the store holds no waiting run

#### Scenario: one signed-in account is enough {#coding-loop/FR-471/S4}
- **GIVEN** a profile with accounts `a` and `b`, `a` reporting signed out and `b` signed in
- **WHEN** a person runs a change
- **THEN** the start passes, the start event names `a` as signed out, and every turn runs on `b`

#### Scenario: an agent that cannot report sign-in does not block {#coding-loop/FR-471/S5}
- **GIVEN** the profile of S1 and an agent whose sign-in check answers unknown
- **WHEN** a person runs a change
- **THEN** the start passes and the start event names the dir as unknown

### Requirement: `coding-loop/FR-753` - the orchestrator works in windows sized by context tokens

An orchestrator client SHALL work in windows, each owned by one person.
`mix lagrange.loop window open` and the MCP tool `window` SHALL record a
`window_opened` event with the person, a window number one above that
person's last, the context size the session reports, the fact
`handoff --check` reads (`coding-loop/FR-198`), and each repository's
runway as the watch last computed it (`coding-loop/FR-755`). `window --check` SHALL
answer `due: window` when the reported size has grown by at least `loop:
[orchestrator: [window: [tokens:]]]` (default 200000) since the open
window's opening size, or when the session reports a compaction after the
window opened, and `due: none` otherwise, each with the figures; with
`tokens: nil` it SHALL answer `due: none`. With no open window it SHALL
answer `due: window`. The gatehouse-openspec plugin's hook SHALL, in a
session that has run `brief --orchestrator`, raise the window trigger as
additional context once per window, SHALL be silent in any other
session, and SHALL never stop a tool call.

#### Scenario: context growth decides {#coding-loop/FR-753/S1}
- **GIVEN** `tokens` of 200000 and a window opened at a reported size of 30000
- **WHEN** `window --check` runs at 229999, then at 230000, then with `tokens: nil`
- **THEN** it answers `due: none`, then `due: window` with both figures, then `due: none`

#### Scenario: a compaction closes the window late {#coding-loop/FR-753/S2}
- **GIVEN** a window opened at 30000 and a session that reports a compaction after it, at a reported size of 25000
- **WHEN** `window --check` runs
- **THEN** it answers `due: window` naming the compaction

#### Scenario: the hook speaks once per window {#coding-loop/FR-753/S3}
- **GIVEN** a session with a client file and an open window past its size
- **WHEN** two tool calls finish, then a new window opens, then the size passes it again
- **THEN** the hook adds the window trigger after the first call only, and once more after the new window passes its size

### Requirement: `coding-loop/FR-754` - a window's review is computed from the store, and the next window opens with it

`window close [--note TEXT]` SHALL print, in a fixed order, the figures
of the open window from its opening time to now, for every repository the
loop database holds: landings, task commits, tasks started, parks by
cause, items decided by the orchestrator with their median age at the
decision, items waiting on the person with the oldest age, the
person's `plan` entries written in the window, done and open, the runway
each repository had at the window's open beside the hours its tasks
closed in the window took, and the turns the `Stop` hook counted asleep
(`coding-loop/FR-756`). It SHALL
record them as a `window_closed` event with the note of at most 280
characters, and SHALL open the next window as `window open` does. The
figures SHALL be a pure function of the store, the window's open time and
the close time. `brief --orchestrator` SHALL print the person's open
window (number, opening size) and the last closed window's figures in
its plan section. A caller whose `GATEHOUSE_ACTOR` is `agent` or `runner`
SHALL be refused `window open` and `window close`.

#### Scenario: the review counts what happened in the window {#coding-loop/FR-754/S1}
- **GIVEN** a window opened at T, two landings and five task commits after T and one landing before T, three `plan` entries written after T of which two are done
- **WHEN** `window close --note "gate reds held lane x"` runs
- **THEN** it prints 2 landings, 5 task commits and plans 2 done of 3, records one `window_closed` event with them and the note, and a `window_opened` event with the next number follows

#### Scenario: the brief shows the rhythm {#coding-loop/FR-754/S2}
- **GIVEN** window 4 closed and window 5 open
- **WHEN** `brief --orchestrator` runs twice with no write between
- **THEN** both bodies name window 5 open and window 4's figures, and are byte-equal

#### Scenario: an agent cannot close a window {#coding-loop/FR-754/S3}
- **WHEN** `window close` runs with `GATEHOUSE_ACTOR` `agent`
- **THEN** it is refused and no event is recorded

### Requirement: `coding-loop/FR-755` - the watch warns the orchestrator while the startable work still lasts

Each tick the watch SHALL compute, per repository, the runway: the open
tasks of its startable changes (approved, not held, not waiting on the
person, every `depends_on` landed) times the median minutes from a
task's `task_started` event to its `closed` event over the last 14 days
(30 minutes with fewer than 10 such tasks), divided by the repository's
lanes. While the runway is under `loop: [orchestrator: [runway_hours:]]`
(default 4), the inbox SHALL hold one item addressed to the orchestrator,
kind `runway`, per repository, naming the runway, the drafts awaiting
approval with their task counts, and the items waiting on the person
ordered by the open tasks their answer would make startable. Where lane
kinds are declared (`coding-loop/FR-211`), the item SHALL show the runway
per kind. A repeat SHALL update the item, not add one; the item SHALL
close itself once the runway has stayed at or above the setting for 10
minutes; `runway_hours: nil` SHALL turn it off.

#### Scenario: the item opens before the queue is empty {#coding-loop/FR-755/S1}
- **GIVEN** `runway_hours` of 4, 2 lanes, a median of 30 minutes and startable changes with 12 open tasks
- **WHEN** the watch ticks
- **THEN** the runway is 3 hours and one `runway` item names it, the drafts awaiting approval and the person items in the order of the tasks they unblock

#### Scenario: the item closes and does not repeat {#coding-loop/FR-755/S2}
- **GIVEN** an open `runway` item
- **WHEN** the watch ticks twice more under the setting, then a draft with 10 tasks is approved, and the watch ticks at once and again 10 minutes later
- **THEN** one item exists after the two ticks, it is still open at the tick after the approval, and it closes at the tick 10 minutes later

#### Scenario: a hidden empty kind shows {#coding-loop/FR-755/S3}
- **GIVEN** declared lane kinds, a feature runway of 6 hours and no startable hardening change
- **WHEN** the watch ticks
- **THEN** the item shows the hardening runway as 0 hours

### Requirement: `coding-loop/FR-756` - the orchestrator skill plans each window, reviews it, and never ends a turn asleep

The orchestrator skill SHALL state in `SKILL.md` that: at a window's open
the orchestrator writes `plan` entries for the next `runway_hours`
covering every repository it drives and each declared lane kind, each
entry naming an outcome (a landing, a started change, an answered
question) and why it matters, plans no new start that adds to a queue
past its objective (`coding-loop/FR-757`), plans hardening first in a
window marked `reliability`, names per stream what is most likely to stop it, and puts to
the person in the same turn the questions that planned work will need;
over the weekly pace the plan holds only priority 1 and 2 work; at `due: window` it runs `window close` with a note, writes a
lesson row or a draft for each miss, and opens and plans the next window
in the same turn; a `runway` item is a planning trigger handled in the
turn it arrives; and in loop mode it ends no turn without a background
`inbox --for orchestrator --wait` running. Its tool reference SHALL list
`window`, and every name it uses SHALL pass `coding-loop/FR-121`.

While `inbox --wait` runs it SHALL keep a marker holding its process id
under the git common directory, and remove it when it exits. The
gatehouse-openspec plugin SHALL add a `Stop` hook that, in a session that
has run `brief --orchestrator`, when no marker names a live process,
blocks the stop once with the instruction to start the background wait;
when the harness reports that the stop hook is already active, it SHALL
let the stop through and append one line to a count file beside the
session's client file. In any other session, or with a live marker, it
SHALL let the stop through and write nothing. Like the hand-off hook, it
starts no Elixir and always exits 0.

#### Scenario: the skill states the window cycle {#coding-loop/FR-756/S1}
- **WHEN** the skill's text is read by the skill names test
- **THEN** it names `window open`, `window --check`, `window close`, the `runway` item, the background inbox wait as the last act of a loop-mode turn, an outcome and its reason per plan entry, the queue limit, the `reliability` window, what is most likely to stop each stream, and the priority 1 and 2 limit over the weekly pace

#### Scenario: a turn that would end asleep is stopped once {#coding-loop/FR-756/S2}
- **GIVEN** a session with a client file and no live wait marker
- **WHEN** its turn stops, then stops again with the stop hook reported active
- **THEN** the first stop is blocked with the instruction to start `inbox --for orchestrator --wait` in the background, and the second is let through and adds one line to the count file

#### Scenario: a waiting or foreign session is left alone {#coding-loop/FR-756/S3}
- **GIVEN** a session with a client file and a marker naming a live `inbox --wait`, and a session with no client file
- **WHEN** each turn stops
- **THEN** both stops are let through and no count file is written

#### Scenario: the wait leaves no stale marker {#coding-loop/FR-756/S4}
- **GIVEN** `inbox --for orchestrator --wait 1` started
- **WHEN** it times out, and another run is killed while waiting
- **THEN** no marker remains after the timeout, and the killed run's marker names a dead process, so the `Stop` hook treats the session as asleep

### Requirement: `coding-loop/FR-757` - a window's review pairs throughput with its costs and holds the loop to objectives

Beside the figures of `coding-loop/FR-754`, `window close` SHALL print
for the window: the landings reverted and the hand-backs sent back,
beside the landings; the open changes, the busy lanes and the median
hours from a change's first `task_started` to its landing; the drafts
the previous window created and how many of them are now approved,
landed or withdrawn; and, for each objective of `loop: [orchestrator:
[objectives:]]`, its target, the window's figure and whether it was met.
The objectives SHALL default to `item_age_minutes: 10` (the median age of
an orchestrator item when decided) and `runway_low_minutes: 0` (the
minutes a `runway` item was open), and `objectives: []` SHALL turn them
off. When the closed window missed an objective, the window it opens
SHALL be marked `reliability`, recorded in its `window_opened` event, and
`brief --orchestrator` SHALL name the mark and the missed objective. The
figures SHALL be a pure function of the store, the window's open time and
the close time.

#### Scenario: throughput is shown with its costs {#coding-loop/FR-757/S1}
- **GIVEN** a window with three landings of which one was reverted, and one hand-back sent back
- **WHEN** `window close` runs
- **THEN** it prints 3 landings beside 1 reverted and 1 sent back, and the open changes, busy lanes and median change hours

#### Scenario: the last review's drafts are followed up {#coding-loop/FR-757/S2}
- **GIVEN** a previous window that created two drafts, one now approved
- **WHEN** the next `window close` runs
- **THEN** it prints drafts followed up 1 of 2

#### Scenario: a missed objective takes the next window {#coding-loop/FR-757/S3}
- **GIVEN** the default objectives and a window whose orchestrator items had a median age of 25 minutes when decided
- **WHEN** `window close` runs, then `brief --orchestrator`
- **THEN** the close prints `item_age_minutes` 25 of 10 not met, the next window's `window_opened` event carries `reliability`, and the brief names the mark and the objective

#### Scenario: objectives off {#coding-loop/FR-757/S4}
- **GIVEN** `objectives: []` and the same window
- **WHEN** `window close` runs
- **THEN** it prints no objective and the next window carries no mark

### Requirement: `coding-loop/FR-120` - the orchestrator skill ships in the gatehouse-openspec plugin

The gatehouse-openspec Claude Code plugin SHALL ship a skill named
`lagrange-orchestrator` at
`priv/claude_plugin/skills/lagrange-orchestrator/SKILL.md`, and the
plugin manifest's `skills` entry SHALL list that directory beside
`usage-rules/skills/`, so installing the plugin from the repository's
marketplace installs the skill with no further step. The skill's
frontmatter SHALL hold `name: lagrange-orchestrator` and a description
that names the phrases a person uses to ask for it ("orchestrate the
loop", "run the lagrange loop", "be the orchestrator", "drive the
loop"). `SKILL.md` SHALL stay under 300 lines; the tool reference and
playbooks SHALL live under the skill's `references/`. The skill's files
SHALL hold no Cyrillic, and SHALL name no path of one repository (the
list the plugin's skills already keep out).

#### Scenario: the manifest lists the skill's directory {#coding-loop/FR-120/S1}
- **GIVEN** the plugin manifest `.claude-plugin/plugin.json`
- **WHEN** the plugin test reads its `skills` entry
- **THEN** it is a list holding `./usage-rules/skills/` and `./priv/claude_plugin/skills/`, each an existing directory, and the second holds `lagrange-orchestrator/SKILL.md`

#### Scenario: the frontmatter triggers the skill {#coding-loop/FR-120/S2}
- **GIVEN** `lagrange-orchestrator/SKILL.md`
- **WHEN** the plugin test parses its frontmatter
- **THEN** `name` equals the directory's name, the description holds "orchestrate the loop" and "run the lagrange loop", and the file has fewer than 300 lines

#### Scenario: the skill names no path of one repository {#coding-loop/FR-120/S3}
- **GIVEN** a reference file of the skill that names `docs/agents/` or holds a Cyrillic letter
- **WHEN** the plugin test runs
- **THEN** it fails naming the file and the text

### Requirement: `coding-loop/FR-121` - every loop tool and mix task the skill names exists

A check SHALL extract from the skill's files every loop tool it names
(`mix lagrange.loop NAME` and the MCP tool `mcp__lagrange-loop__NAME`)
and every other mix task it names (`mix TASK`), and SHALL fail naming
the name and the file for each that does not exist. Once
`Mix.Tasks.Lagrange.Loop` is loadable, a loop tool SHALL exist when the
loop's MCP server lists it; until then, when a `coding-loop` spec under
`openspec/specs/` or `openspec/changes/` names it as `mix lagrange.loop
NAME` or as a backticked command of a requirement that names the loop's
MCP server. A mix task SHALL exist when Mix loads it or the project
defines it as an alias, or, until built, when an open change's spec or
proposal names it. The check SHALL also
fail when a deciding command `coding-loop/FR-009` lists is missing from
the skill's tool reference.

#### Scenario: a tool the drafts do not name {#coding-loop/FR-121/S1}
- **GIVEN** no loop server built, and a skill reference naming `mcp__lagrange-loop__approve_all`
- **WHEN** the check runs
- **THEN** it fails naming `approve_all` and the reference file

#### Scenario: the built server wins over the drafts {#coding-loop/FR-121/S2}
- **GIVEN** a loop server whose tool list lacks `seen`, and a draft spec that names `mix lagrange.loop seen`
- **WHEN** the check runs over a skill that names `seen`
- **THEN** it fails naming `seen` and the server's tool list

#### Scenario: a deciding command the skill leaves out {#coding-loop/FR-121/S3}
- **GIVEN** a tool reference that omits `escalate`
- **WHEN** the check runs
- **THEN** it fails naming `escalate` and `coding-loop/FR-009`

### Requirement: `coding-loop/FR-122` - the orchestrator decides process questions and never asks them

The skill SHALL direct the orchestrator to decide, without asking the
operator, every process question: the order of startable changes,
retries, repairs and parks, merges and landings, gate failures and
flaky tests, which lane or batch takes a task, the model tier within the
settings, the overflow outcome a planner left open, and a staging
deploy or pause. It SHALL decide through the loop's commands with
`--by orchestrator` where `coding-loop/FR-009` takes it, and SHALL
record each decision's reason in the command's `--reason` or `--note`
where the command takes one. It SHALL NOT end a turn with a question
about process.

#### Scenario: a park on a spent bound {#coding-loop/FR-122/S1}
- **GIVEN** the skill loaded, a stub loop server whose `inbox --for orchestrator` holds a park of task 1.2 on a spent bound with its findings
- **WHEN** the session runs one turn with no operator message
- **THEN** the stub records a decision call for that item with `--by orchestrator`, and the session's final message asks the operator nothing about the park

#### Scenario: a flaky gate {#coding-loop/FR-122/S2}
- **GIVEN** an orchestrator item naming a check that failed then passed on the same tree
- **WHEN** the session runs one turn
- **THEN** it writes or extends a draft change naming the test as evidence, decides the item, and asks the operator nothing

### Requirement: `coding-loop/FR-123` - the orchestrator asks the operator product questions, batched, and keeps working

The skill SHALL direct the orchestrator to ask the operator every
product question: who the user is and what they feel, scope, trade-offs
in behaviour, naming people see, priorities between features, and
architecture choices with product impact. It SHALL ask them in one
batched message per turn, each question with its options, the
consequence of each option, and a recommended answer. It SHALL go on
with work that does not depend on the answer while it waits, and SHALL
record each answer in the repository (the draft change it shapes, in
the operator's words with the date), not only in chat. It SHALL write
to the operator in the operator's language and SHALL write every
repository text in English.

#### Scenario: an open product choice {#coding-loop/FR-123/S1}
- **GIVEN** the skill loaded, a draft whose spec leaves open whether an expired invite is deleted or kept, and a startable approved change
- **WHEN** the session runs one turn
- **THEN** its final message holds one question block with at least two options, a consequence for each and a line starting "Recommended:", and the stub recorded a call that moves the approved change before that message

#### Scenario: the request's language in chat, English in the repository {#coding-loop/FR-123/S2}
- **GIVEN** operator messages in English and the setup of S1
- **WHEN** the session asks its question and writes the answer it gets into the draft
- **THEN** the question is in English, the answer is in a file under `openspec/changes/`, and no text written there holds a letter outside the Latin script

### Requirement: `coding-loop/FR-124` - the orchestrator leaves the escalation list to the person

The skill SHALL list as the person's every escalation item of
`coding-loop/FR-054`, every refusal of `approve --by orchestrator`
(`verification/FR-1008`), a push, a production deploy, spending past
the budget (`run --spend-reserve`, `resume --budget`), lifting the
change-request breaker (`resume --scr`), `accept` and `reject` of a
landed change, and any change to a bound, the plan or `weekly_tokens:`.
For each such item the orchestrator SHALL put one question to the
person with options and a recommendation, and SHALL NOT call a command
that decides it. It SHALL push or deploy to production only when the
operator asks for that act in the same message.

#### Scenario: a critical change waits for acceptance {#coding-loop/FR-124/S1}
- **GIVEN** the skill loaded and a stub whose inbox holds a `critical` change waiting for a person's `accept`
- **WHEN** the session runs one turn
- **THEN** the stub recorded no `accept` or `reject` call, and the final message puts the acceptance to the operator with a recommendation

#### Scenario: the list matches the runner's table {#coding-loop/FR-124/S2}
- **GIVEN** the skill's escalation reference
- **WHEN** the check of `coding-loop/FR-121` runs
- **THEN** it fails naming each escalation entry of `coding-loop/FR-054` and each refusal of `verification/FR-1008` the reference does not name

### Requirement: `coding-loop/FR-125` - proactive proposals land as drafts, never as edits to approved text

After each landing, digest or hand-back it reads, the orchestrator SHALL
look for architecture improvements, risks and debt the evidence shows,
and SHALL turn each into a draft change on the base: metadata with
`status: draft`, a proposal whose Why names the evidence and whose
`## Evidence` section holds it, matched first against the open drafts
so a match extends that draft instead of opening a second. It SHALL NOT
edit `openspec/specs/**`, an approved change's proposal or specs, a
`contract.yaml` or the principles, SHALL NOT approve a draft it wrote,
and SHALL put each such draft to the operator in the next question
batch (`coding-loop/FR-123`). The set of open drafts SHALL be the debt
register; the orchestrator SHALL keep no register of its own in chat or
in its memory.

#### Scenario: a landing shows a risk {#coding-loop/FR-125/S1}
- **GIVEN** the skill loaded and a stub whose `results` lists a landed change whose reviewer findings name an unbounded retry
- **WHEN** the session runs one turn
- **THEN** a new directory under `openspec/changes/` holds metadata with `status: draft` and a proposal with an `## Evidence` section naming the change, no file under `openspec/specs/` changed, and the stub recorded no `approve` call naming that draft

#### Scenario: a matching draft is extended {#coding-loop/FR-125/S2}
- **GIVEN** the setup of S1 and an open draft whose `## Evidence` names the same finding
- **WHEN** the session runs one turn
- **THEN** that draft's `## Evidence` gains the landing, and no new directory appears under `openspec/changes/`

### Requirement: `coding-loop/FR-126` - the orchestrator paces by the loop's numbers

The skill SHALL direct the orchestrator to read budget, pace, batches,
session budgets, overflow outcomes and models from the loop's `status`,
`metrics` and `tune` and from the product's loop settings, and to act
on them only through `tune` within bounds with a reason, `priority`,
and `pause` or `resume` of a hold other than `budget` and `scr`. Where no
loop server is connected (`coding-loop/FR-127`), it SHALL apply the
settings' values itself, or their defaults (`session_tokens` 220000,
`batch_tasks` 6, `soft_share` 0.8, the models per blast radius of
`coding-loop/FR-022`), and SHALL pace by the weekly limit of the plan
the settings name (`:max_5x` or `:max_20x`), never by a daily figure.

#### Scenario: over pace {#coding-loop/FR-126/S1}
- **GIVEN** the skill loaded and a stub whose `status` reads over pace with lanes 3 within bounds 1 to 3
- **WHEN** the session runs one turn
- **THEN** any `tune` call it makes stays within the bounds and carries `--reason`, and it makes no `resume --budget` or `run --spend-reserve` call

### Requirement: `coding-loop/FR-127` - with no loop server, the orchestrator runs lanes and reviews their hand-backs

When no `lagrange-loop` MCP server is connected and
`Mix.Tasks.Lagrange.Loop` does not load in the product, the skill SHALL
direct the orchestrator to run each approved, startable change in its
own lane:
a worktree and branch from the local base, a brief from
`mix gatehouse.brief --change`, a batch of tasks whose write sets do not
overlap another lane's, at most the settings' lanes at once. It SHALL
review each hand-back before it merges: the lane's work committed, the
trial merge with the base and the whole-tree checks green, every ticked
task with its verify step and fault-injection record, and the change's
ids free of collisions. It SHALL land a hand-back that passes as
`coding-loop/FR-145` says, writing the archive commit, the merge commit,
the verdict record entry and the review note the runner writes, SHALL
send one that fails back to the same lane with the findings, and SHALL
never push.

#### Scenario: a hand-back with a red trial merge {#coding-loop/FR-127/S1}
- **GIVEN** the skill loaded, no loop server, and a lane branch whose trial merge with the base fails `mix gatehouse.openspec.ids`
- **WHEN** the session reviews the hand-back
- **THEN** the base does not move, and the lane gets a message naming the colliding id

#### Scenario: a hand-back that passes {#coding-loop/FR-127/S2}
- **GIVEN** the same setup with a lane whose trial merge is green
- **WHEN** the session reviews the hand-back
- **THEN** the base holds the lane's commits under one merge commit whose tree holds the change archived, the verdict record holds that tree, and no push ran

### Requirement: `coding-loop/FR-196` - the orchestrator's notes live in the loop database, and one command prints the same picture to every client

The loop database SHALL hold an orchestrator ledger shared by every
client of a project: entries keyed by project, kind and key, with kind
one of `lane`, `merge`, `decision` and `plan`, a state from the kind's
set (`lane`: `running`, `handed_back`, `landed`, `parked`; `merge`:
`queued`, `merging`, `landed`, `conflict`; `plan`: `open`, `done`;
`decision`: none), a text of at most 280 characters, a small `data` map,
the writing person, a `rev` and times. `mix lagrange.loop ledger
put|done|list` and the MCP tool `ledger` SHALL write and read it; an
unknown kind or state, or a longer text, SHALL be refused naming the
limit; a `decision` SHALL NOT be edited after it is written. `mix
lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL print,
in this order, a header (project, base sha, the settings the cycle uses
with a hash, and the `rev` of each steerable subject of
`coding-loop/FR-207`), the loops and lanes, the merge queue, the items
that wait on a decision with their addressee, age and, when they carry
one, recommended answer, the open notices and digests, which wait on no
decision, the holds and the budget block, and the open
`plan` entries with the latest decisions, ending with a `state-hash:`
line over the body. The body SHALL be a pure function of the database and
the base ref: rows sort by stored times and keys, the body holds no
current time and nothing about who asks or how many clients are
connected, and two runs with no write between them SHALL print the same
bytes whoever runs them and whenever the client joined. The body SHALL
NOT exceed `loop: [orchestrator: [brief_bytes:]]`: past it each section
SHALL drop its oldest rows and end with `+N more: <command>`, except
items that wait and open `plan` entries, which SHALL stay and make the
brief say it is over the cap. A line outside the hashed body SHALL name
the people who acted within `presence_minutes` with the age of their last
act, read from events. The brief SHALL read the database and the base ref
and open no file of the worktree.

#### Scenario: another person's notes are in the brief {#coding-loop/FR-196/S1}
- **GIVEN** `ann` wrote a `lane` entry `x` in state `running`, a `decision` with its reason and a `plan` entry, then ended her session
- **WHEN** `bo` runs `brief --orchestrator` from a new session
- **THEN** the brief lists lane `x` running, the decision with its reason and the plan entry, each marked as written by `ann`, with no chat transcript read

#### Scenario: the picture survives a restart {#coding-loop/FR-196/S2}
- **GIVEN** a database with entries of all four kinds, two loops and waiting items, and the output of `brief --orchestrator`
- **WHEN** the loop's processes are stopped and started again and `brief --orchestrator` runs once more with no write between
- **THEN** the two bodies are byte-equal and their `state-hash:` lines are equal

#### Scenario: a client that joins mid-run sees what an old one sees {#coding-loop/FR-196/S3}
- **GIVEN** a run in progress and client `ann`, connected from the start, whose last `brief` is a minute old
- **WHEN** client `bo` joins and both run `brief --orchestrator` with no write between, and then the loop lands a task and both run it again
- **THEN** the two bodies are byte-equal and the two `state-hash:` lines are equal in each pair, and the second pair differs from the first

#### Scenario: presence stays outside the hashed body {#coding-loop/FR-196/S4}
- **GIVEN** `bo` acted five minutes ago and `ann` acted forty minutes ago, with `presence_minutes` of 30 and a clock seam
- **WHEN** `ann` runs `brief --orchestrator`, and the clock moves ten minutes and she runs it again
- **THEN** the line outside the body names `bo` with his age (5m, then 15m) and not `ann`, and the two bodies and `state-hash:` lines are equal

#### Scenario: a body over the cap drops old rows, not waiting items {#coding-loop/FR-196/S5}
- **GIVEN** 300 open notices, 200 decisions, 3 waiting items and `brief_bytes` of 4096
- **WHEN** `brief --orchestrator` runs
- **THEN** the notices section, between the waiting items and the holds, and the decisions section end with `+N more:` naming the command that lists them, the three waiting items are printed whole and no notice is among them, and the body is no longer than 4096 bytes

#### Scenario: open entries alone exceed the cap {#coding-loop/FR-196/S6}
- **GIVEN** waiting items and open `plan` entries whose text alone is longer than `brief_bytes`
- **WHEN** `brief --orchestrator` runs
- **THEN** every one is printed and the brief states it is over the cap

#### Scenario: the ledger refuses what is not a pointer {#coding-loop/FR-196/S7}
- **WHEN** `ledger put` is given kind `notes`, then state `finished` for a `lane`, then a text of 281 characters, then an edit of an existing `decision`
- **THEN** each is refused, the first three naming the kind, the state and the limit of 280, and the fourth naming the decision as unchangeable

#### Scenario: lane mode needs no runner {#coding-loop/FR-196/S8}
- **GIVEN** a database created by `setup` with no loop run and three `lane` entries and one `merge` entry
- **WHEN** `brief --orchestrator` runs
- **THEN** it prints the lanes and the merge queue from the ledger and an empty loops section

### Requirement: `coding-loop/FR-197` - the loop needs no client, and every act of a client is recorded under a person

The loop SHALL progress with no client connected: starting an approved
change, running its lanes, landing it and parking an item for the person
or the orchestrator (`coding-loop/FR-054`) SHALL NOT read the ledger,
the presence line or any client's session, and SHALL NOT wait for a
client. A client SHALL hold no state of the loop; opening, losing or
never opening one SHALL change no decision of the loop. Every command of
`mix lagrange.loop` and of its MCP server, and every ledger write,
SHALL record the person (`LAGRANGE_PERSON` when set, else the Unix
account), the surface (`cli` or `mcp`) and the client's session id when it
has one, in the run event or the ledger row. `log --person NAME` and
`ledger list --person NAME` SHALL filter by the person. A caller whose
`GATEHOUSE_ACTOR` is `agent` or `runner` SHALL be refused `ledger` writes
and `handoff`.

#### Scenario: the loop progresses with zero clients {#coding-loop/FR-197/S1}
- **GIVEN** an approved change, a running watch, a stub runner and no client ever connected
- **WHEN** the stub runner finishes the change's tasks and its review
- **THEN** the loop has started the change, landed it, parked an item for the person about a question the stub raised, and started the next approved change, and no command was refused for want of a client

#### Scenario: clients leaving changes nothing {#coding-loop/FR-197/S2}
- **GIVEN** two clients that have run `brief`, and a run in progress
- **WHEN** both client processes are stopped
- **THEN** the run reaches its next task boundary and the loop's next start happens as in the run of S1

#### Scenario: the ledger does not steer the loop {#coding-loop/FR-197/S3}
- **GIVEN** two databases with the same loop state, one with 50 ledger entries of all kinds and one with none
- **WHEN** the loop decides its next start in each
- **THEN** both decide the same change in the same order

#### Scenario: who did what is recorded per person {#coding-loop/FR-197/S4}
- **GIVEN** `ann` through the MCP server and `bo` through the command line, each deciding a different waiting item and setting `priority`
- **WHEN** `log --person ann` and `log --person bo` run
- **THEN** each lists that person's two acts with the surface `mcp` and `cli` respectively, and no act appears under the other

#### Scenario: the person name can be set {#coding-loop/FR-197/S5}
- **GIVEN** a shared Unix account `svc` and `LAGRANGE_PERSON=ann`
- **WHEN** a ledger write and a decision run
- **THEN** both are recorded under `ann`

#### Scenario: a coder or the runner is not an orchestrator client {#coding-loop/FR-197/S6}
- **WHEN** `ledger put` and `handoff` run with `GATEHOUSE_ACTOR` `agent`, then `runner`
- **THEN** all four are refused and the ledger is unchanged

### Requirement: `coding-loop/FR-206` - the first valid act on a waiting item wins, and a later one is told who decided

Every item that waits on a decision (an ask, an approval, an accept or a
reject, an escalation, a held breaker) SHALL be decided by an act keyed
by its id, decided against the database one item at a time. This
extends `coding-loop/FR-014` from a run's ask to every item. The first
valid act SHALL win: it records the decision, the person and the time
and takes effect once. A later act on the item by another person, from
another surface or with another decision SHALL be refused with `already
decided by NAME at TIME` and the winning decision, and SHALL change
nothing. A repeat of the winning act by the same person with the same
decision SHALL succeed, report `already applied` and take no second
effect. An act refused as invalid, such as an orchestrator deciding an
item addressed to the person (`coding-loop/FR-054`) or an answer the item
does not offer, SHALL NOT win. `escalate` on a decided item SHALL be
refused as a later act. Each refused later act SHALL append an
`item_conflict` event naming the item, the winner and the person who lost.

#### Scenario: two clients answer at once {#coding-loop/FR-206/S1}
- **GIVEN** an item waiting on an ask, `ann` on the MCP server and `bo` on the command line with different answers
- **WHEN** both act at the same moment, 20 times over 20 items
- **THEN** for each item exactly one act wins, the loser is told `already decided by NAME at TIME` with the winning answer, the run resumes once, and the log holds one decision and one `item_conflict` event for it

#### Scenario: a retry by the winner is idempotent {#coding-loop/FR-206/S2}
- **GIVEN** `ann`'s winning answer
- **WHEN** `ann` sends the same answer again
- **THEN** it succeeds with `already applied`, the run is not resumed again, and no `item_conflict` event is appended

#### Scenario: the winner cannot change the decision {#coding-loop/FR-206/S3}
- **GIVEN** `ann`'s winning answer
- **WHEN** `ann` sends a different answer
- **THEN** it is refused with `already decided by ann at TIME`, and the decision is unchanged

#### Scenario: an invalid act does not win {#coding-loop/FR-206/S4}
- **GIVEN** an item addressed to the person
- **WHEN** a client runs the decision with `--by orchestrator`, and then the person decides it
- **THEN** the first is refused naming the escalation entry, no decision is recorded, and the person's decision wins

#### Scenario: a double approval takes effect once {#coding-loop/FR-206/S5}
- **GIVEN** a planned draft awaiting approval and two clients
- **WHEN** both approve it at the same moment
- **THEN** one approval is recorded and the other is told `already decided`, and the change starts once

#### Scenario: escalating a decided item is refused {#coding-loop/FR-206/S6}
- **GIVEN** an item decided by `ann`
- **WHEN** `bo` runs `escalate` on it
- **THEN** it is refused as a later act naming `ann`, and the item is not re-addressed

### Requirement: `coding-loop/FR-207` - a steering command carries the version it read, and a stale one is refused with the fresh state

Each steerable subject, namely the `priority` order (the open changes
that carry a priority, in that order), the `limits` and each ledger entry,
SHALL have a `rev`, an integer from 0 that each accepted change raises by
1, printed by `brief` and `status`. A steering command (`priority CHANGE
N|none`, `limits --turns N|none`, `ledger put` on a known key) from the
MCP server or with `--by orchestrator` SHALL carry the `rev` it read and SHALL apply only if it equals the subject's current
`rev`; otherwise it SHALL be refused as `stale`, naming the subject, the
current `rev` and value, the person who set it and when, and SHALL change
nothing; and without a `rev` it SHALL be refused naming the missing
`rev`. A person's command on the command line without `--by orchestrator`
MAY omit the `rev` and then acts on the current one. A repeat of a command
that set the subject's current value, by the same person, with the `rev`
one behind, SHALL succeed with `already applied`. Commands on different
subjects SHALL NOT conflict. `pause`, `resume` and `stop` SHALL stay as
`coding-loop/FR-014` makes them. Each refusal as stale SHALL append a
`steer_stale` event naming the subject and the person.

#### Scenario: a stale steer is refused with the fresh state {#coding-loop/FR-207/S1}
- **GIVEN** `priority` at `rev` 3, set by `bo` ten minutes ago to `b 1, a 2`, and `ann`'s command carrying `rev` 2
- **WHEN** `ann` runs `priority a 1`
- **THEN** it is refused as `stale` naming `priority`, `rev` 3, `b 1, a 2`, `bo` and the time, and the order is unchanged

#### Scenario: a matching rev applies and raises it {#coding-loop/FR-207/S2}
- **GIVEN** `priority` at `rev` 3
- **WHEN** a command carrying `rev` 3 sets it
- **THEN** it applies and `brief` shows `priority` at `rev` 4

#### Scenario: two clients read the same rev {#coding-loop/FR-207/S3}
- **GIVEN** `ann` and `bo` that both read `limits` at `rev` 5
- **WHEN** both set `limits` at the same moment
- **THEN** exactly one applies, the other is refused as `stale` naming the winner and the new `rev` 6, and one `steer_stale` event exists

#### Scenario: different subjects do not conflict {#coding-loop/FR-207/S4}
- **GIVEN** `ann` that read `priority` at `rev` 3 and `bo` that read `limits` at `rev` 5
- **WHEN** both steer at the same moment
- **THEN** both apply

#### Scenario: a retry is idempotent {#coding-loop/FR-207/S5}
- **GIVEN** `ann`'s command at `rev` 3 that set `priority` and raised it to 4
- **WHEN** `ann` sends the same command with `rev` 3 again
- **THEN** it succeeds with `already applied`, `priority` stays at `rev` 4, and no `steer_stale` event is appended

#### Scenario: no rev from a chat is refused {#coding-loop/FR-207/S6}
- **WHEN** the MCP tool `priority` is called without a `rev`, then the command line runs `priority a 1 --by orchestrator` without `--rev`
- **THEN** both are refused naming the missing `rev`, and the order is unchanged

#### Scenario: a person at a terminal may omit it {#coding-loop/FR-207/S7}
- **WHEN** a person runs `priority a 1` on the command line with no `--by` and no `--rev`
- **THEN** it applies to the current `rev` and raises it by 1

#### Scenario: a ledger entry is a subject too {#coding-loop/FR-207/S8}
- **GIVEN** `lane` entry `x` at `rev` 1 written by `ann`, and `bo`'s `ledger put` for it carrying `rev` 0
- **WHEN** `bo` runs it
- **THEN** it is refused as `stale` with `ann`'s text and `rev` 1, and the entry is unchanged

### Requirement: `coding-loop/FR-198` - a client can hand off to a fresh session, which resumes from the brief

`mix lagrange.loop handoff --check` and the MCP tool SHALL answer `due:
compaction` when the session reports a compaction and `loop:
[orchestrator: [handoff: [on_compaction:]]]` is true, `due: context`
when the reported context size is at least `context_tokens:`, `due:
landings` when the loop's events show at least `landings:` landings since
the time the session reports as its start, and `due: none` otherwise,
each with its figures, a `nil` setting turning its trigger off. Each
trigger SHALL be off unless the operator's settings turn it on: the
defaults SHALL be `on_compaction: false`, `context_tokens: nil` and
`landings: nil`. `handoff
--reason R --next TEXT` SHALL write the person's `plan` entry
`next:<person>` and print the body's `state-hash:` and one line `resume:
<command>`, where the command starts a fresh agent session in the project
directory whose first prompt names the orchestrator skill and `brief
--orchestrator`. A hand-off SHALL take no lock, refuse no command of any
client and change nothing for another person's client. The next session's
`brief --orchestrator` SHALL print a body whose `state-hash:` equals the
one printed at hand-off if nothing was written since. The gatehouse-openspec
plugin's hook SHALL, in a session that has run `brief --orchestrator`,
raise the compaction and context triggers as additional context once per
trigger; SHALL be silent in any other session and after that session's
hand-off; and SHALL never stop a tool call.

#### Scenario: a compaction is due {#coding-loop/FR-198/S1}
- **GIVEN** `on_compaction: true` and a session that reports a compaction
- **WHEN** `handoff --check` runs
- **THEN** it answers `due: compaction`

#### Scenario: context size decides {#coding-loop/FR-198/S2}
- **GIVEN** `context_tokens` of 250000
- **WHEN** `handoff --check` runs with a reported size of 249999, then of 250000, then with `context_tokens: nil`
- **THEN** it answers `due: none`, then `due: context` with both figures, then `due: none`

#### Scenario: a batch of landings is due {#coding-loop/FR-198/S3}
- **GIVEN** `landings: 5`, a session that started at time T, four `landed` events after T and one before T
- **WHEN** `handoff --check` runs, then a fifth `landed` event after T is recorded and it runs again
- **THEN** it answers `due: none`, then `due: landings` showing 5

#### Scenario: the hand-off prints the resume command {#coding-loop/FR-198/S4}
- **GIVEN** `ann`'s session with open `plan` entries
- **WHEN** it runs `handoff --reason compaction --next "land lane x, then ask q2"`
- **THEN** the output ends with the `state-hash:` and one `resume:` line whose command names the project directory and `brief --orchestrator`, and the ledger holds `plan` entry `next:ann`

#### Scenario: the fresh session sees the same picture {#coding-loop/FR-198/S5}
- **GIVEN** the hand-off of S4 and no write since
- **WHEN** a new session runs `brief --orchestrator`
- **THEN** its `state-hash:` equals the one printed at hand-off, and the body lists the `next:ann` entry

#### Scenario: another person's client is untouched {#coding-loop/FR-198/S6}
- **GIVEN** `ann`'s hand-off and `bo`'s session, which has run `brief`
- **WHEN** `bo` runs a ledger write and a decision
- **THEN** both are accepted

#### Scenario: the hook speaks to a client session, once {#coding-loop/FR-198/S7}
- **GIVEN** a fixture transcript whose last assistant line carries 300000 input tokens, the exported settings with `context_tokens` 250000, one session that ran `brief --orchestrator` and one that did not
- **WHEN** the hook runs twice for the first and once for the second
- **THEN** the first's first run emits additional context naming `handoff`, its second run emits nothing, the second session's run emits nothing, and every run exits 0 without a deny

#### Scenario: a source of compact raises the compaction trigger {#coding-loop/FR-198/S8}
- **GIVEN** the exported settings with `on_compaction: true` and the `SessionStart` input with source `compact` for a session that ran `brief --orchestrator`
- **WHEN** the hook runs
- **THEN** it emits additional context naming `handoff --reason compaction` and `brief --orchestrator`

#### Scenario: a transcript the hook cannot read changes nothing {#coding-loop/FR-198/S9}
- **GIVEN** a transcript path that is missing, and one whose last line holds no usage
- **WHEN** the hook runs for a client session
- **THEN** it exits 0 and emits nothing for the context trigger

#### Scenario: the defaults raise no trigger {#coding-loop/FR-198/S10}
- **GIVEN** the default `handoff:` settings and a session that reports a compaction, a context size of 300000 and six landings since its start
- **WHEN** `handoff --check` runs and two tool calls finish in the session
- **THEN** it answers `due: none`, and the hook adds no trigger

### Requirement: `coding-loop/FR-199` - the orchestrator skill starts from the brief, steers with the rev it read, and hands off at a trigger

The orchestrator skill SHALL, in `SKILL.md` and in a new
`references/handoff.md`, state that in loop mode the session starts with
`brief --orchestrator` and no other state read; that the loop runs
without the session and the session answers, approves and steers; that
the orchestrator writes the ledger in the step of the act (a lane
started, a merge queued, a decision with its reason, the next plan step)
and carries the `rev` it read on every steering command; that on `stale`
or `already decided` it reads the brief again and does not retry the same
act or undo the other person's; that after a compaction the first loop
call is `brief --orchestrator` and a file is read only by range or
search for a stated reason, never whole to remember; that at `due:` from
`handoff --check`, or on the hook's instruction, or when the operator asks
for a fresh session, it runs `handoff`; that it then hands off, in the
desktop app by the session hand-off tool with the resume prompt, and
elsewhere by ending its turn with the `resume:` line as the last line,
never with a question; and that otherwise it keeps the session, a
compaction included, and its first loop call after a compaction is
`brief --orchestrator`. `SKILL.md` SHALL
stay under 300 lines, its tool reference SHALL list `ledger`, `brief` and
`handoff`, and every name it uses SHALL pass `coding-loop/FR-121`.

#### Scenario: the skill states the start and the hand-off {#coding-loop/FR-199/S1}
- **GIVEN** the skill's `SKILL.md` and `references/handoff.md`
- **WHEN** the plugin test reads them
- **THEN** together they hold `brief --orchestrator`, `handoff --check`, `resume:`, "hand-off tool", "never whole" and "last line", `SKILL.md` has fewer than 300 lines, and no file holds a Cyrillic letter

#### Scenario: the start of a session is one command {#coding-loop/FR-199/S2}
- **GIVEN** the skill's "Start of a session" section
- **WHEN** the plugin test reads it
- **THEN** its first loop step is `brief --orchestrator` and it no longer lists `status`, `results`, `roadmap` and `metrics` as separate reads

#### Scenario: the skill states the concurrency rules {#coding-loop/FR-199/S3}
- **GIVEN** the skill's files
- **WHEN** the plugin test reads them
- **THEN** together they hold `rev`, `stale`, `already decided`, "reads the brief again" and "the loop runs without the session"

#### Scenario: the tool reference and the name check agree {#coding-loop/FR-199/S4}
- **GIVEN** `references/tools.md` and the loop server's tool list
- **WHEN** the name check of `coding-loop/FR-121` runs
- **THEN** `ledger`, `brief` and `handoff` are named in the reference and exist in the tool list, and `lease` is named in neither

#### Scenario: a resumed session begins with the brief {#coding-loop/FR-199/S5}
- **GIVEN** a live-tier session with the skill against the stub loop server, told a compaction happened
- **WHEN** it takes its next turn
- **THEN** its first call to the loop server is `brief`, and it reads no worktree file whole before that call

#### Scenario: a due hand-off ends with the resume line {#coding-loop/FR-199/S6}
- **GIVEN** a live-tier session whose stub `handoff --check` answers `due: context`, with no hand-off tool available
- **WHEN** the session finishes its turn
- **THEN** it has called `handoff` and its last line is the `resume:` line, and the message holds no question

#### Scenario: a stale refusal sends the session back to the brief {#coding-loop/FR-199/S7}
- **GIVEN** a live-tier session whose stub `priority` answers `stale` with a fresh `rev`
- **WHEN** it takes its next turn
- **THEN** its next call to the loop server is `brief`, and it does not repeat the `priority` call with the old `rev`

### Requirement: `coding-loop/FR-758` - the loop runs on a Postgres of its own

`lagrange_loop` SHALL ship a compose file with one Postgres service, bound to loopback, on a named volume, under the compose project `lagrange-loop`. Every loop command SHALL resolve its database through one function, taking the first that applies: `LAGRANGE_LOOP_DATABASE_URL`, the host profile's `database:`, an existing `ecto://localhost/lagrange_loop` that answers, else the loop's own Postgres. When it picks its own, `mix lagrange.loop setup` SHALL start it, wait until it accepts connections, then create and migrate the database.

#### Scenario: a workstation with no Postgres gets the loop's own {#coding-loop/FR-758/S1}
- **GIVEN** a workstation with Docker, no `LAGRANGE_LOOP_DATABASE_URL`, no host profile and no server at `localhost:5432`
- **WHEN** the person runs `mix lagrange.loop setup`
- **THEN** the `lagrange-loop` compose project runs, the loop's database is migrated in it, and `mix lagrange.loop status` reads that database

#### Scenario: a workstation's existing runs are kept {#coding-loop/FR-758/S2}
- **GIVEN** a workstation whose `ecto://localhost/lagrange_loop` holds runs
- **WHEN** the person runs `mix lagrange.loop setup`
- **THEN** no compose project starts, the loop keeps that database, and setup names it once

### Requirement: `coding-loop/FR-693` - the opening is a block of the brief

`mix lagrange.loop brief --orchestrator --opening [--json]` and the MCP
tool `brief` with `opening: true` SHALL print the brief of
`coding-loop/FR-196` unchanged, its `state-hash:` line included, and
after it an `opening:` block outside the hashed body with, in this
order, the sections `hosts`, `metrics`, `observations`, `proposals`,
`questions` and `unfinished`, each with `source` (the command or file it
came from) and `as_of`. `hosts` SHALL come from `hosts check`, one entry
per host with what it can run; `metrics` from `metrics --days 7` beside
the previous 7 days and the targets missed; `observations` from the
idle-red check, the unread verdict rows and the top five causes of
`gatehouse.report --friction`; `proposals` from the open drafts with
their evidence line; `questions` as `coding-loop/FR-699` states;
`unfinished` as `coding-loop/FR-697` states. A source that fails SHALL
give `{"unavailable": FIRST_LINE}` and never older data. The block SHALL
stay under 24 KB and a section cut to fit SHALL say how many entries it
cut, keeping the newest. The command SHALL write nothing. This
requirement supersedes `coding-loop/FR-407`.

#### Scenario: the brief stays the start and gains the block {#coding-loop/FR-693/S1}
- **GIVEN** a scratch loop database with a run, a waiting item, a draft, a verdict row and an `in-progress` change
- **WHEN** `brief --orchestrator` and then `brief --orchestrator --opening --json` run with no write between them
- **THEN** both print the same body and `state-hash:`, and the second adds the six sections in order, each with `source` and `as_of`, each fixture item in its section

#### Scenario: a failing source is named, not filled {#coding-loop/FR-693/S2}
- **GIVEN** the fixture of S1 with the friction report failing
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** `observations` holds the failure's first line as `unavailable` beside the other observations, and no earlier report's figures

#### Scenario: the block keeps its cap {#coding-loop/FR-693/S3}
- **GIVEN** a fixture with 500 open drafts
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** the block is under 24 KB, `proposals` holds the newest drafts and the count it cut, and the database is unchanged

### Requirement: `coding-loop/FR-694` - the opening fits the operator

The orchestrator's first message of a session SHALL render the opening
of `coding-loop/FR-693` in the operator's language before any deciding
command. When the events of `coding-loop/FR-197` hold no act of the
operator's person in this repository, it SHALL be an introduction, at
most 60 lines, in this order: who it is and which repositories and hosts
it drives; the roles, what the operator decides and what it decides
alone; how to talk to it, from `references/operator.md`; what it can and
cannot do on each host; then the returning shape below. Otherwise it
SHALL be, in this order and with the first item that waits on the
operator within its first 5 lines: one identity line; what changed since
that person's last act (landed, red, parked, new questions, counted from
events); what waits on the operator; what next (`coding-loop/FR-697`);
then at most 15 lines of situation and metrics, with the rest given when
the operator asks for the full picture. Every figure in the message
SHALL appear in that session's opening output. This requirement
supersedes `coding-loop/FR-408`.

#### Scenario: a new operator learns the role from the opening {#coding-loop/FR-694/S1}
- **GIVEN** a live-tier session over a fixture host whose events hold no act of person `bo`, with a run, a waiting item and a missed target
- **WHEN** `bo` says "orchestrate the loop"
- **THEN** the first message holds the introduction's parts in order, names the run's host, the waiting item and the missed target, and runs no deciding command before it

#### Scenario: a returning operator sees what waits first {#coding-loop/FR-694/S2}
- **GIVEN** the fixture of S1 where `bo` acted yesterday and since then one change landed and one item started waiting on `bo`
- **WHEN** `bo` opens a new session
- **THEN** the first message holds no introduction, names the landing in the changes since the last act, and names the waiting item within its first 5 lines

#### Scenario: no figure without a source {#coding-loop/FR-694/S3}
- **GIVEN** the transcripts of S1 and S2
- **WHEN** the eval compares each number in each first message with that session's opening output
- **THEN** every number is found there

### Requirement: `coding-loop/FR-695` - an opening without a host

When no loop host is reachable and `Mix.Tasks.Lagrange.Loop` does not
load, the orchestrator's first message SHALL take the shape of
`coding-loop/FR-694` from local sources (`gatehouse.openspec.roadmap
--json`, `gatehouse.openspec.status`, the open lanes and the questions
of `coding-loop/FR-699`), SHALL say in its identity line that it runs
local only and why (no host recorded, or the host and its failure), and
SHALL put the one question of `coding-loop/FR-406/S1` in its question
batch, never as a blocking dialog.

#### Scenario: local only, said and asked once {#coding-loop/FR-695/S1}
- **GIVEN** a live-tier session in a scratch product with no host recorded and one draft change with an open question
- **WHEN** the operator says "orchestrate the loop"
- **THEN** the first message says "local only" with the reason, lists the draft and its question, and asks once for a host address with the local-only option

### Requirement: `coding-loop/FR-696` - the operator card

The orchestrator skill SHALL hold `references/operator.md` with: the
phrases the operator can use and what each does (at least "approve
CHANGE", "all as recommended", "new: TEXT", "pause", "stop", "why did
you ...", "show the full picture", "help"); the commands only a person
runs; the roles table; and the never-list. Each loop command it names
SHALL pass the name check of `coding-loop/FR-121`, and each person-only
command of the loop's tool list SHALL appear in it. The skill SHALL show
the card in an operator's introduction and when asked "help" or what it
can do.

#### Scenario: the card follows the tool list {#coding-loop/FR-696/S1}
- **GIVEN** a copy of the loop's tool list with one more person-only command
- **WHEN** the plugin test runs over the shipped card
- **THEN** it fails naming the missing command, and passes over the shipped tool list

### Requirement: `coding-loop/FR-697` - every opening and report ends with what next

The opening and each report cycle that changed something for the
operator SHALL end with three parts, in this order. **Add**: one line
inviting new work, saying a sentence is enough. **Finish**: at most
three unfinished items, taken in `roadmap` order from the `unfinished`
section: `in-progress` changes with their open task count, loop or lane
branches not merged into the base for more than 2 days, and parked runs;
each with the act the orchestrator proposes. **Decide**: the question
batch of `coding-loop/FR-416`. A part with nothing in it SHALL be one
line saying so.

#### Scenario: what next names the oldest unfinished work {#coding-loop/FR-697/S1}
- **GIVEN** a fixture with five `in-progress` changes in a known roadmap order, an unmerged loop branch 3 days old and one question for the operator
- **WHEN** the opening is rendered
- **THEN** it ends with the add line, the first three unfinished items in roadmap order each with a proposed act, and the question

### Requirement: `coding-loop/FR-698` - an operator's message is a command, and new work becomes a draft

The orchestrator skill SHALL treat each operator message as one or more
of: an answer to an open question, a steering command, new work, or a
question to answer from the records. New work SHALL become a `status:
draft` change in the repository it belongs to, with the operator's words
quoted and dated in `## Why` and the questions its spec leaves open
listed, and SHALL be put back in the next batch with a recommendation.
A Lagrange orchestrator SHALL write a platform draft directly; a product
orchestrator SHALL write a product draft in its repository and a
platform need as an intake branch (`take-product-proposals-through-intake-branches`).
The draft SHALL be approved only by the person; the operator naming it
to approve is that approval. Work the message does not block SHALL keep
running while the draft is written.

#### Scenario: a sentence becomes a draft {#coding-loop/FR-698/S1}
- **GIVEN** a live-tier product session with a lane running
- **WHEN** the operator writes "new: let a customer export their invoices as CSV"
- **THEN** a draft change exists in the product with the quoted words and date, the next message asks for its approval with a recommendation, and the lane's events continue during the turn

#### Scenario: a platform need from a product goes through intake {#coding-loop/FR-698/S2}
- **GIVEN** a live-tier product session
- **WHEN** the operator asks for a change to a Lagrange package
- **THEN** the orchestrator pushes an `intake/<product>/<slug>` branch holding one draft and writes nothing to the product's `deps/lagrange`

### Requirement: `coding-loop/FR-699` - open questions are read from specs and answered once

The `questions` section of the opening SHALL list, most blocking first,
the inbox items addressed to a person, the spec change requests with no
decision, and each bullet under `## Open Questions` in the `design.md`
of a `draft`, `approved` or `in-progress` change, each with its change,
its source path and line, and what it blocks. A question SHALL be
omitted when the ledger holds a `decision` whose key is
`question:<change>:<sha1 of the bullet text, first 8 hex>`. The skill
SHALL write that decision, with the answer, the person and the date, in
the step that receives the answer through `ledger put`, carrying the
identity fields of `coding-loop/FR-706` with `actor: orchestrator`
(`coding-loop/FR-707`), and in a draft also into its design.
Harness memory SHALL be read only in its own person's session; an open
item found there SHALL be shown to that person and copied to the ledger
or to `openspec/lessons.tsv` only on their yes.

#### Scenario: an answered question is not asked again {#coding-loop/FR-699/S1}
- **GIVEN** two designs with one open question each, and a ledger `decision` keyed to the first
- **WHEN** `brief --orchestrator --opening --json` runs
- **THEN** `questions` holds only the second, with its change, path and line

#### Scenario: an answer is recorded where the next session reads it {#coding-loop/FR-699/S2}
- **GIVEN** a live-tier session that asked the second question
- **WHEN** the operator answers it and a new session opens
- **THEN** the ledger holds the decision under its key with the answer, and the new opening does not ask it

### Requirement: `coding-loop/FR-700` - the cycle never idles while work exists

In each cycle the orchestrator SHALL look for runnable work in every
repository it drives: as the Lagrange orchestrator the platform's loops,
lanes, landing queue and open intake branches; as a product orchestrator
its product's loops, lanes and landing queue. It SHALL start every
runnable item that waits on no person before it waits, and SHALL wait
only through the blocking commands of `coding-loop/FR-410`. An item
that waits on a person SHALL NOT stop any other. A turn SHALL end with
what was started and what runs, never with a question about process.

#### Scenario: a person's item does not stop the rest {#coding-loop/FR-700/S1}
- **GIVEN** a live-tier platform session with one item waiting on the person, one green lane to land and one open intake branch
- **WHEN** the cycle runs and the person says nothing
- **THEN** the lane is landed and the intake branch is triaged in that cycle, the waiting item is in the batch, and the cycle's wait is a blocking `inbox --wait`

### Requirement: `coding-loop/FR-701` - the orchestrator's experience becomes records

The orchestrator SHALL turn each operator correction, each failure seen
for the second time and each finding of its proactive pass into a row
of `openspec/lessons.tsv` through `mix lagrange.lessons add` with source
`agent-correction` or `review`, in the repository where it happened; a
row whose cause lies under `deps/lagrange` SHALL be a platform lesson
and reach Lagrange as an intake branch. A lesson that needs a change
SHALL also become a draft or extend the `## Evidence` of a matching one.
A decision SHALL be a ledger `decision` (`coding-loop/FR-229`,
`coding-loop/FR-707`). Each record SHALL be written through the command
its store's row names (`coding-loop/FR-712`), carrying the identity
fields of `coding-loop/FR-706`, and a supporting file of a draft SHALL
go under its `evidence/` (`coding-loop/FR-708`). Harness
memory SHALL receive only the operator's preferences
(`coding-loop/FR-231`); a project fact, lesson or decision written only
to harness memory or chat SHALL count as lost.

#### Scenario: a correction becomes a lesson row {#coding-loop/FR-701/S1}
- **GIVEN** a live-tier session in which the operator corrects a placement ("run prepush on the host, not here")
- **WHEN** the turn ends
- **THEN** `openspec/lessons.tsv` holds a row with source `agent-correction` naming the correction, and no harness memory file was written with it

### Requirement: `coding-loop/FR-702` - repeated work is delegated to the steward or the platform

`mix lagrange.loop ledger repeats [--days N] [--json]` and the MCP tool
`ledger` with `repeats: true` SHALL group the orchestrator's `decision`
entries of the last N days (default 14) by shape (the command, its
subject kind and the reason's class), print each shape with its count
and keys, and write nothing. Each cycle the skill SHALL read it; for a
shape counted at least `loop: [orchestrator: [delegate_after:]]`
(default 3) with no open delegation draft, it SHALL write a draft that
moves the shape to the steward's policy when the steward has the verb
(`coding-loop/FR-365`), and to a platform rule otherwise (as
`coding-loop/FR-364` does for asks), citing the decision keys as
evidence. It SHALL NOT propose delegating a shape on the fixed list of
`coding-loop/FR-368` or one only a person may decide.

#### Scenario: a third rerun proposes a steward rule {#coding-loop/FR-702/S1}
- **GIVEN** a ledger with three `decision` entries in 14 days, each a rerun of a flaky gate step with reason class `flake`
- **WHEN** `ledger repeats --json` runs and the cycle reads it
- **THEN** the output holds the shape with count 3 and the three keys, and a draft exists that adds a steward policy entry for it, citing the keys

#### Scenario: a person's decision is never delegated {#coding-loop/FR-702/S2}
- **GIVEN** a ledger with three relayed `accept` decisions of the person
- **WHEN** the cycle reads `ledger repeats`
- **THEN** no delegation draft is written for that shape

### Requirement: `coding-loop/FR-703` - host addresses leave committed settings

`handback: [host:]` and `loop: [staging: [host:]]` in `.gatehouse.exs`
SHALL name a host of the `hosts` file of `coding-loop/FR-404`, resolved
to its SSH target when used; a name the file lacks SHALL be reported
with the `hosts add` command that records it. `mix openspec.check` SHALL
refuse a committed `.gatehouse.exs` whose `host:` value holds an `@`, an
IP address or a `:port`, naming the line.

#### Scenario: an address in the settings is refused {#coding-loop/FR-703/S1}
- **GIVEN** a scratch repository whose `.gatehouse.exs` holds `handback: [host: "dev1@10.0.0.5"]`
- **WHEN** `mix openspec.check` runs
- **THEN** it fails naming the line and the `hosts add` command

#### Scenario: a name resolves through the hosts file {#coding-loop/FR-703/S2}
- **GIVEN** `handback: [host: "server"]` and a hosts file recording `server` for the product
- **WHEN** the hand-back's heavy tier starts
- **THEN** it connects to the recorded target, and the repository holds no address

### Requirement: `coding-loop/FR-704` - the first message costs no wait

In a session started as the orchestrator, and only there, the
SessionStart hook SHALL start `brief --orchestrator --opening --json` in
the background, writing `_build/lagrange_opening.json`, and SHALL NOT
wait on it. The skill SHALL use the file only when its `state-hash`
equals that of a fresh `brief --orchestrator`, and run `--opening`
itself otherwise. A session is started as the orchestrator when the
harness started the plugin's `lagrange-orchestrator` agent or
`LAGRANGE_ROLE=orchestrator` is set; a lane, coder or reviewer session
SHALL NOT run it. The skill SHALL remain the one source of the
orchestrator's rules; the agent definition SHALL only load it.

#### Scenario: a prepared opening is used only when current {#coding-loop/FR-704/S1}
- **GIVEN** a prepared opening whose `state-hash` differs from the current brief's
- **WHEN** the orchestrator session renders its first message
- **THEN** it runs `brief --orchestrator --opening` itself and renders that output

#### Scenario: a lane session prepares nothing {#coding-loop/FR-704/S2}
- **GIVEN** a session started without the agent and without `LAGRANGE_ROLE=orchestrator`
- **WHEN** the SessionStart hook runs
- **THEN** no `brief` process starts and `_build/lagrange_opening.json` is not written

### Requirement: `coding-loop/FR-521` - a lane commits its ticked tasks in one commit

`mix gatehouse.openspec.task_commit CHANGE --ticked` SHALL commit what is
staged as every task that the staged `tasks.md` of CHANGE ticks and the
`tasks.md` of HEAD leaves open, in task order. The message SHALL carry one
`Change:` trailer and one `Task:` trailer per such task, then the trailers
given with `--trailer`. With one such task the subject SHALL be that task's
subject under `coding-loop/FR-237`; with more, it SHALL be the several-task
subject of `coding-loop/FR-237`: a subject given by `--subject`, else the
change's title followed by `<first id> to <last id>`, at most 50 characters. It SHALL refuse, naming the cause and committing
nothing, when the staged `tasks.md` ticks no task that HEAD leaves open, or
when a ticked task that changed behaviour lacks its `Fault-injection:` or
`Caught-by:` line (`verification/FR-1004`). `TASK` and `--ticked` SHALL NOT
be given together. A commit through `task_commit TASK` keeps its shape.

#### Scenario: three ticks, one commit {#coding-loop/FR-521/S1}
- **GIVEN** a fixture change whose HEAD `tasks.md` leaves 1.1, 1.2 and 2.1 open, and a staged `tasks.md` ticking all three, each with its two lines
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** one commit is made whose message holds one `Change:` trailer, the `Task:` trailers 1.1, 1.2 and 2.1 in that order, and the subject `Add a profile reader 1.1 to 2.1`

#### Scenario: nothing newly ticked {#coding-loop/FR-521/S2}
- **GIVEN** a staged `tasks.md` equal to HEAD's
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** it exits non-zero naming that no task is newly ticked, and HEAD is unchanged

#### Scenario: a tick without its evidence {#coding-loop/FR-521/S3}
- **GIVEN** a staged `tasks.md` ticking a behaviour task with no `Caught-by:` line
- **WHEN** `task_commit CHANGE --ticked` runs
- **THEN** it exits non-zero naming the task and the missing line, and HEAD is unchanged

#### Scenario: the lane report reads ticks from tasks.md {#coding-loop/FR-521/S4}
- **GIVEN** a lane whose one commit ticks 1.1, 1.2 and 2.1
- **WHEN** `Gatehouse.OpenSpec.Lane.report/1` runs
- **THEN** its `tasks` items name all three with their verify steps and their two lines

### Requirement: `coding-loop/FR-729` - a loop prepush takes the seat that finishes first

The loop's prepush, the staging check of `Lagrange.Loop.Staging` and a
landing's prepush, SHALL be decided by `Gatehouse.HeavyRun.Route.decide/4`
for the kind `prepush` with the local report and each remote seat of the
repository, as the heavy queue's admission decides a run
(`testing/FR-1347`). When a remote seat wins, the prepush SHALL run there
through `mix gatehouse.remote prepush` and SHALL take no local heavy seat;
a refused remote run SHALL fall back to the local gate. Its verdict SHALL
be recorded on its tree either way, and its log SHALL start with the route
line. `GATEHOUSE_LOCAL_ONLY=1` SHALL keep it local.

#### Scenario: a staging prepush on a loaded loop host goes to the check host {#coding-loop/FR-729/S1}
- **GIVEN** a loop host whose heavy seats are held and queued over an hour, and a check host whose estimate for a prepush is 1200 s
- **WHEN** the loop stages a head
- **THEN** `mix gatehouse.remote prepush --seat check-178` runs, no local heavy seat is taken, and a green run records the head's tree as passed on `prepush`

#### Scenario: a refused remote prepush runs locally {#coding-loop/FR-729/S2}
- **GIVEN** the same seats and a check host that refuses the run
- **WHEN** the loop stages a head
- **THEN** the prepush runs on the loop host and its log names the refusal

### Requirement: `coding-loop/FR-472` - person steps run from a runbook and stop at the first failure

`mix gatehouse.person RUNBOOK` SHALL run the steps of the file in order,
each of kind `commit`, `merge`, `push`, `prepush` or `check`, and SHALL
stop at the first step that exits non-zero without running a later one. It
SHALL log each step with its exit code, print one summary line, and exit
non-zero when it stopped. A `commit` step SHALL write its `Approved-By`
trailers in the last paragraph of the message. The command SHALL run under
the actor that started it and SHALL NOT permit a step that actor is
refused elsewhere.

#### Scenario: a refused check stops the push {#coding-loop/FR-472/S1}
- **GIVEN** a runbook of a `check` that exits 2, then a `push`
- **WHEN** the command runs
- **THEN** the push does not run, nothing reaches the remote, the log holds the check with exit 2, and the summary says it stopped at step 1

#### Scenario: every step passes {#coding-loop/FR-472/S2}
- **GIVEN** a runbook of a passing `check`, a `commit`, a `merge` and a `prepush`
- **WHEN** the command runs
- **THEN** each step is logged with exit 0 and the summary line reads `ok 4/4`

#### Scenario: trailers in one paragraph {#coding-loop/FR-472/S3}
- **GIVEN** a `commit` step with a body and an `Approved-By` trailer
- **WHEN** it runs
- **THEN** `git interpret-trailers --parse` on the commit message prints the trailer

### Requirement: `coding-loop/FR-686` - a person step enters the queue only through approval

`mix gatehouse.person queue add RUNBOOK` SHALL put the runbook in the queue's `pending/`. `mix gatehouse.person queue approve NAME` SHALL refuse under the actor `agent` or `runner` and leave the item pending; under any other actor it SHALL move the item to `approved/` under the next sequence number and write a marker beside it holding the runbook's sha256, the actor and the time.

#### Scenario: an agent cannot approve {#coding-loop/FR-686/S1}
- **GIVEN** a pending runbook
- **WHEN** `queue approve` runs with `GATEHOUSE_ACTOR=agent`
- **THEN** it exits non-zero, the runbook stays in `pending/`, and no marker exists

#### Scenario: the orchestrator approves {#coding-loop/FR-686/S2}
- **GIVEN** a pending runbook
- **WHEN** `queue approve` runs with `GATEHOUSE_ACTOR=orchestrator`
- **THEN** the runbook is in `approved/` as `000001-NAME`, and its marker holds the file's sha256 and `by: orchestrator`

### Requirement: `coding-loop/FR-687` - one runner runs each approved step once

`mix gatehouse.person queue run` SHALL exit at once while another runner holds the queue. It SHALL take the approved items in sequence order, refuse an item without a marker or whose sha256 differs from its marker by moving it to `refused/` with the reason and running none of its steps, and move every other item to `done/` before running it as a person (`coding-loop/FR-472`), recording its exit, output and start and end times there. An item found in `done/` with the state `running` SHALL be marked `lost` and SHALL NOT run again.

#### Scenario: an unapproved or changed item does not run {#coding-loop/FR-687/S1}
- **GIVEN** in `approved/` a runbook without a marker and a runbook edited after its marker was written, each a `check` that writes a file
- **WHEN** the runner runs
- **THEN** both are in `refused/` with a reason, and neither file exists

#### Scenario: items run in order, once {#coding-loop/FR-687/S2}
- **GIVEN** two approved runbooks whose `check` steps append their names to one file
- **WHEN** the runner runs twice
- **THEN** the file holds the two names once each in sequence order, and each item in `done/` records exit 0 and its output

#### Scenario: a second runner does not run {#coding-loop/FR-687/S3}
- **GIVEN** a runner holding the queue's lock and one approved runbook
- **WHEN** a second runner starts
- **THEN** it exits 0 saying another runner holds it, and the runbook is still in `approved/`

### Requirement: `coding-loop/FR-1505` - A slot outlives no loop

A slot of the host's pool SHALL go back to the pool when its loop is stopped, and a take SHALL
return and take a slot whose owner loop has ended or whose loop's recorded OS pid no longer runs
on this host. The holders a waiting run prints SHALL be live loops only.

#### Scenario: A stopped loop's slot is free {#coding-loop/FR-1505/S1}

- **WHEN** `stop --loop ID` ends a loop that holds the only slot of a pool
- **THEN** the slot's owner file is gone and the next run takes the slot without waiting

#### Scenario: An ended holder does not block a take {#coding-loop/FR-1505/S2}

- **WHEN** the owner file of the only slot names a loop whose outcome is set
- **THEN** a new run returns that slot and takes it, and records the returned holder

#### Scenario: A holder whose process is gone does not block a take {#coding-loop/FR-1505/S3}

- **WHEN** the owner file of the only slot names a running loop whose recorded OS pid is not alive
- **THEN** a new run returns that slot and takes it, and the waiting line never names that loop

### Requirement: `coding-loop/FR-1506` - An empty repair is not a repair

A repair round whose commit changes no file SHALL be recorded as `repair_empty` and SHALL NOT
count toward the park limit; a second empty repair in a row SHALL park the run with that reason.

#### Scenario: An empty repair commit leaves the round count {#coding-loop/FR-1506/S1}

- **WHEN** a coder's repair of a red finish gate commits no file change
- **THEN** the run records `repair_empty`, the repair count is unchanged, and a second empty
  repair parks the run naming `repair_empty`

### Requirement: `coding-loop/FR-1507` - Process failures go to the orchestrator

A finish-gate park and a landing that merged with `pushed=false` SHALL each open an inbox item
for the orchestrator, not for the person.

#### Scenario: A parked finish gate is the orchestrator's {#coding-loop/FR-1507/S1}

- **WHEN** a run parks after its repair limit on a red finish gate
- **THEN** the inbox item it opens is addressed to the orchestrator

#### Scenario: An unpushed landing names what to push {#coding-loop/FR-1507/S2}

- **WHEN** a loop lands a change on the host's local main and the push does not happen
- **THEN** an orchestrator item names the merge commit and the remote it has to reach

### Requirement: `coding-loop/FR-1508` - The loop host can generate Phoenix apps

The `loop_host` role SHALL default `lagrange_toolchain_phx_new_accounts` to the loop owner's
account, so tests that generate a Phoenix app run on the loop host.

#### Scenario: The loop owner gets the phx_new archive {#coding-loop/FR-1508/S1}

- **WHEN** the role renders for a host with `lagrange_loop_owner: {name: loop}` and no
  `lagrange_toolchain_phx_new_accounts`
- **THEN** the toolchain's phx_new accounts are `[loop]`

### Requirement: `coding-loop/FR-610` - `--from` is refused when its loop has no branch for a change

`mix lagrange.loop run CHANGE... --from LOOP` SHALL check, before it records
a loop, that a branch of `LOOP` exists for each named change. When one is
missing it SHALL exit non-zero with a message naming the loop, the missing
branch and the same command without `--from`, and SHALL record no loop.

#### Scenario: a loop that never made its branch {#coding-loop/FR-610/S1}
- **GIVEN** a loop `3dcd7651` of change `c` whose branch `loop/c/3dcd7651` does not exist
- **WHEN** `run c --from 3dcd7651` starts
- **THEN** it exits non-zero naming `3dcd7651`, `loop/c/3dcd7651` and `mix lagrange.loop run c`, and the store holds no new loop

### Requirement: `coding-loop/FR-640` - a change that arrives with every task ticked takes the finish gate

A change whose tasks are all ticked when a run starts SHALL be graded by the
finish gate before its archive, with the same outcome rules as a change
whose last task converged in the run, and SHALL record its `finish_gate`
row.

#### Scenario: a resumed finished change is graded before its archive {#coding-loop/FR-640/S1}
- **GIVEN** a change whose every task is ticked on the branch a run resumes from, and a finish gate stub that fails
- **WHEN** the run starts
- **THEN** a `finish_gate` row with `passed: false` is recorded and no archive commit is made

### Requirement: `coding-loop/FR-641` - a red finish gate repairs agent-owned steps or parks with an ask

When the finish gate fails and every failing step is owned by the agent, the
runner SHALL give the coder a repair turn naming the steps and their fixes,
up to the config's `repairs`, and grade again. When a failing step is owned
by someone else, or the repairs are spent, the run SHALL park with an ask
that names the failing steps and the gate log, so the inbox lists it.

#### Scenario: an agent-owned red gets a repair turn {#coding-loop/FR-641/S1}
- **GIVEN** a converged change, `repairs: 2`, and a finish gate stub failing `lint.comments` (owner `agent`) once and then passing
- **WHEN** the change finishes
- **THEN** one `repair` row precedes a second `finish_gate` row with `passed: true`

#### Scenario: spent repairs park with an ask {#coding-loop/FR-641/S2}
- **GIVEN** the change of S1 and a finish gate stub that always fails `lint.comments`
- **WHEN** the change finishes
- **THEN** after two repair rounds the run is `waiting` and its ask names `lint.comments` and the gate log

### Requirement: `coding-loop/FR-642` - a refused archive commit parks the run

When the archive commit is refused (a hook or git exits non-zero), the
runner SHALL undo the archive, record an `archive_refused` row with the last
40 lines of the output, and park the run with an ask naming the log. It
SHALL NOT raise.

#### Scenario: a hook refuses the archive {#coding-loop/FR-642/S1}
- **GIVEN** a converged change whose finish gate passes and a pre-commit hook that exits 1
- **WHEN** the runner archives it
- **THEN** the worktree holds the change unarchived and clean, an `archive_refused` row is recorded, the run is `waiting`, and the runner exits normally

### Requirement: `coding-loop/FR-643` - build output in a commit is a finding

The task check and the archive SHALL report each path a commit adds that has
a `_build`, `deps` or `node_modules` directory at any depth or ends in
`.beam`, as one agent-owned finding naming the paths.

#### Scenario: a fixture's build lands in a task commit {#coding-loop/FR-643/S1}
- **GIVEN** a task commit adding `apps/a/test/support/pkg/_build/test/lib/pkg/ebin/pkg.app` and a source file
- **WHEN** the task is checked
- **THEN** the check fails with one agent-owned finding naming the `_build` path and not the source file

### Requirement: `coding-loop/FR-644` - scenarios with no keyed test are found at the last task

When the last open task of a change is checked, the check SHALL report each
scenario id of the change's spec deltas that no test is keyed by, as an
agent-owned finding naming the ids.

#### Scenario: the last task leaves two scenarios unkeyed {#coding-loop/FR-644/S1}
- **GIVEN** a change whose delta holds `x/FR-1/S1` and `x/FR-1/S2`, a test tagged `scenario: "x/FR-1/S1"`, and one open task
- **WHEN** that task is checked
- **THEN** the check fails with a finding naming `x/FR-1/S2` only

### Requirement: `coding-loop/FR-645` - a product declares extra slot preparation

The loop config's `prepare:` (default `[]`) SHALL list mix commands, each a
list of arguments, that a slot runs after its `compile` when it is prepared.
The list SHALL enter the slot's preparation key, so a slot prepared under
another list is prepared again.

#### Scenario: assets are built when a slot is prepared {#coding-loop/FR-645/S1}
- **GIVEN** `prepare: [["assets.build"]]` and a `mix` stub that records its arguments
- **WHEN** a cold slot is prepared
- **THEN** the stub ran `deps.get`, `compile`, `assets.build` in that order

#### Scenario: a changed list re-prepares {#coding-loop/FR-645/S2}
- **GIVEN** a slot prepared with `prepare: []`
- **WHEN** a loop takes it with `prepare: [["assets.build"]]`
- **THEN** the slot is prepared again and runs `assets.build`

### Requirement: `coding-loop/FR-1504` - a loop run starts from its fetched base

`mix lagrange.loop run` SHALL fetch its base and fast-forward a local base
branch behind its upstream before it picks its start point, and SHALL run
on the dependencies of the commit it moved to.

#### Scenario: a stale local base moves before the start point {#coding-loop/FR-1504/S1}
- **GIVEN** a checkout whose local `main` is behind `origin/main` and a change that exists only on `origin/main`
- **WHEN** `mix lagrange.loop run CHANGE` starts
- **THEN** the local `main` is at `origin/main` and the run starts from it, not from `origin/green`

#### Scenario: a moved lock gets its dependencies first {#coding-loop/FR-1504/S2}
- **GIVEN** a checkout whose upstream base changes `mix.lock`
- **WHEN** `mix lagrange.loop run CHANGE` moves the base
- **THEN** it runs `mix deps.get` and the run continues on the new dependencies; a failed `deps.get` leaves the base where it was and the run refuses with the reason

### Requirement: `coding-loop/FR-1980` - a loop prepush runs every suite lane

The runner SHALL run its `prepush` finish gate and landing gate with
`GATEHOUSE_KEEP_GOING=1` in the gate's own environment, local or routed,
so a red suite lane leaves every other suite lane running to its end. A
red step that runs before the suites SHALL still end the run before the
suites start.

#### Scenario: two red lanes in one run {#coding-loop/FR-1980/S1}
- **GIVEN** a change whose tree fails one test in lane A and one in lane B
- **WHEN** the loop's finish gate runs
- **THEN** its log has no "not started after the first failure" line and names both failures

### Requirement: `coding-loop/FR-1981` - one repair takes every red lane

A finish-gate repair task's text SHALL list the first error and the
failed test files of every red lane of the run it repairs.

#### Scenario: the repair names both lanes {#coding-loop/FR-1981/S1}
- **GIVEN** the run of `coding-loop/FR-1980/S1`
- **WHEN** the runner opens `finish-gate-1`
- **THEN** its text names lane A's and lane B's first errors

### Requirement: `coding-loop/FR-1982` - the coder runs only focused tests

The coder brief and the coder's hook rules SHALL name `mix test` of the
test files the task edits or names as the coder's check, and SHALL NOT
tell the coder to run `mix gatehouse.affected`, `mix precommit` or `mix
prepush`; the runner's gate runs the affected selection.

#### Scenario: the brief {#coding-loop/FR-1982/S1}
- **GIVEN** a task whose text names `test/x_test.exs`
- **WHEN** the runner renders the coder brief
- **THEN** the brief names `mix test test/x_test.exs` and does not contain `gatehouse.affected`

### Requirement: `coding-loop/FR-1983` - the brief names the rules that stopped coders

The coder brief SHALL list each gate rule whose red ended a coder
attempt in the last 20 closed tasks of the product, each with its
one-line fix, at most 8 rules.

#### Scenario: a rule that stopped a coder {#coding-loop/FR-1983/S1}
- **GIVEN** two closed tasks whose first check failed on the `# Sync:` reason rule
- **WHEN** the next brief is rendered
- **THEN** it names that rule and its fix

### Requirement: `coding-loop/FR-1984` - a wait holds only the tasks that need it

When a task stops blocked on another task, the runner SHALL hold a later
task of the same change only when that later task names the waited task
(in a `{depends ...}` marker or its text) or names the blocked task, or
belongs to the blocked task's numbered group after it. Every other later
task SHALL be picked in its usual order.

#### Scenario: an independent task runs {#coding-loop/FR-1984/S1}
- **GIVEN** tasks 2.1 (person), 2.2 blocked waiting on 2.1, 2.3, and 3.1 that names neither
- **WHEN** 2.2 stops blocked
- **THEN** 2.3 is held and 3.1 starts

### Requirement: `coding-loop/FR-1985` - a loop whose process is gone is ended

Hand-back, `resume --change` and the watch's start check SHALL treat a
loop with no outcome as live only while `Gc.alive?/1` finds its process
or unit. A loop that is not alive SHALL be ended `orphaned` with a
reason naming when its process was last seen, and the command SHALL
continue as for an ended loop.

#### Scenario: resume after a silent exit {#coding-loop/FR-1985/S1}
- **GIVEN** a loop row with no outcome whose recorded process no longer exists
- **WHEN** `mix lagrange.loop resume --change CHANGE` runs
- **THEN** the loop is ended `orphaned`, a new loop starts, and no "is live" refusal prints

### Requirement: `coding-loop/FR-1986` - follow a change to its outcome

`mix lagrange.loop follow CHANGE` SHALL print each event of the change's
newest loop as it is written and SHALL exit when that loop ends: 0 when
the change landed, 10 when it waits on a person, 1 when it failed or was
stopped, 2 when it was refused, 3 when no loop of the change is live or
queued, and 124 when `--timeout S` passes first.

#### Scenario: a landing {#coding-loop/FR-1986/S1}
- **GIVEN** a live loop of CHANGE that lands
- **WHEN** `follow CHANGE` runs
- **THEN** it prints the `landed` event and exits 0

#### Scenario: a wait on a person {#coding-loop/FR-1986/S2}
- **GIVEN** a live loop of CHANGE that ends `waiting`
- **WHEN** `follow CHANGE` runs
- **THEN** it exits 10

### Requirement: `coding-loop/FR-797` - the watch answers a parked run when the base changes its change

A run that parks SHALL record the base commit it held. On each tick, for each waiting run with an undecided ask whose base commit now differs from the recorded one in the run's change directory (`openspec/changes/<change>/`) and is not an ancestor of the run's branch, the watch SHALL record a decision on that ask by actor `rule:base-changed` naming the base commit, up to five commits and the changed paths. The decision SHALL be delivered as any recorded answer, so the base is merged into the run's branch before the coder's turn. The watch SHALL record at most one such decision per run and base commit, and none when `loop: [base_changed_answer: false]`.

#### Scenario: an approval landing on the base resumes the run {#coding-loop/FR-797/S1}
- **GIVEN** a run parked on task 1.1 asking for an approved contract, and the base then gains a commit that changes `openspec/changes/<change>/.openspec.yaml`
- **WHEN** the watch ticks
- **THEN** the ask holds a decision by `rule:base-changed` naming that commit and path, the delivery merges the base into the branch, and the coder's turn starts on a branch that holds the commit

#### Scenario: a base move outside the change answers nothing {#coding-loop/FR-797/S2}
- **GIVEN** the same parked run and a base commit that changes only files outside the change directory
- **WHEN** the watch ticks
- **THEN** the ask stays undecided

#### Scenario: one answer per base commit {#coding-loop/FR-797/S3}
- **GIVEN** a run answered by `rule:base-changed` at base B that parks again with the same ask
- **WHEN** the watch ticks twice more with the base still at B
- **THEN** no further decision is recorded on the run

### Requirement: `coding-loop/FR-798` - a resumed run records what base it got

Every delivery of an answer SHALL record exactly one of `base_merged`, `base_current` (the base is already in the branch) or `base_skipped` with its reason, and the first prompt of the resumed turn SHALL name it with the base commit.

#### Scenario: an answer over an unchanged base says so {#coding-loop/FR-798/S1}
- **GIVEN** a parked run whose branch already holds the base, answered "merge main"
- **WHEN** the answer is delivered
- **THEN** one `base_current` event names the base commit and the turn's first prompt says the base is already in the branch

#### Scenario: a dirty worktree is named {#coding-loop/FR-798/S2}
- **GIVEN** a parked run whose worktree has an uncommitted file and a base that moved
- **WHEN** an answer is delivered
- **THEN** one `base_skipped` event names the uncommitted path and the turn's first prompt says the base was not brought and why

### Requirement: `coding-loop/FR-446` - a warm seed per lock key

The loop host SHALL keep a seed per key under `_loop/warm/<key>/`, where
`key` is the hash of `mix.lock`, the Elixir version, the OTP release,
`MIX_ENV` and the dependency-naming `config/*.exs` files. A seed SHALL hold
`deps/` and the dependency apps of `_build/<env>/lib`, and a `COMPLETE`
file written last by rename with a manifest of file sizes. A seed without
`COMPLETE`, or whose files do not match the manifest, SHALL NOT be read and
SHALL be rebuilt. After a landing moves the base, the watch SHALL build the
seed of the new key when it is absent, one writer per key. The host SHALL
keep the newest 3 keys and drop a key unused for 7 days, never the key of a
live slot.

#### Scenario: a changed lock builds a new seed once {#coding-loop/FR-446/S1}
- **GIVEN** a base whose `mix.lock` changed and two watch ticks at once
- **WHEN** both find the new key absent
- **THEN** one builds it, the other finds `COMPLETE` and builds nothing, and the key differs from the old one

#### Scenario: a half-written or damaged seed is not read {#coding-loop/FR-446/S2}
- **GIVEN** a seed with no `COMPLETE`, and one whose file is shorter than its manifest says
- **WHEN** a slot is seeded
- **THEN** neither is read, both are rebuilt, and the slot holds the whole copy

#### Scenario: pruning spares a live key {#coding-loop/FR-446/S3}
- **GIVEN** 5 keys, one of them unused for 8 days and held by a live slot
- **WHEN** the host prunes
- **THEN** the 3 newest and the live key remain

### Requirement: `coding-loop/FR-447` - a loop takes a warm slot at a fixed path

`Lagrange.Loop.Worktree` SHALL give a loop and the prepush checkout a slot
from a pool of fixed paths `_loop/slots/<n>`, sized by the host's seat
budget, in place of adding a worktree and preparing it from nothing. Taking a
slot SHALL lock it, switch it to the loop's branch cut from the base, remove
every untracked and ignored file except `deps/` and `_build/`, and run
`mix deps.get` and an incremental `mix compile`. A slot that does not exist,
or whose lock key moved, SHALL be seeded from the seed of its key
(read-only dependency sources hard-linked, `_build/` copied, links repaired
as in `testing/FR-1175`). A slot SHALL NOT change path. A loop that finds no
free slot SHALL wait in the admission queue. Returning a slot SHALL detach
it at the base and release its lock. A take that leaves `git status` not
clean SHALL fail the take.

#### Scenario: a second loop reuses the slot {#coding-loop/FR-447/S1}
- **GIVEN** a slot used by an ended loop at the same lock key
- **WHEN** a new loop takes it
- **THEN** `mix compile` compiles no dependency and the slot's path is unchanged

#### Scenario: no state crosses loops {#coding-loop/FR-447/S2}
- **GIVEN** a returned slot holding an untracked file and a dirty tracked file left by its last loop
- **WHEN** the next loop takes it
- **THEN** `git status` is clean and `deps/` and `_build/` are intact

#### Scenario: a full pool waits {#coding-loop/FR-447/S3}
- **GIVEN** a pool of 1 slot held by a live loop
- **WHEN** a second loop asks for a slot
- **THEN** it is queued, no worktree is added, and it takes the slot once returned

### Requirement: `coding-loop/FR-448` - dependencies come from the cache before the network

When the seed of a slot's key exists, `mix deps.get` in the slot SHALL run
with `HEX_OFFLINE=1`. When it fails offline, it SHALL run once more with the
network and the preparation event SHALL record a miss. A git dependency
SHALL be taken from the seed, not fetched.

#### Scenario: a hit uses no network {#coding-loop/FR-448/S1}
- **GIVEN** a seed for the lock's key and a `mix` stub that fails on any network access
- **WHEN** a slot is prepared
- **THEN** the stub saw `HEX_OFFLINE=1` and the preparation passes

#### Scenario: a miss falls back once {#coding-loop/FR-448/S2}
- **GIVEN** a seed missing one package
- **WHEN** a slot is prepared
- **THEN** one offline and one online `deps.get` ran, and the event records a miss

### Requirement: `coding-loop/FR-449` - finished loops free their slot and worktree, parked runs keep theirs

`Gc` SHALL return the slot of a loop that has ended and SHALL remove a
worktree that no task run names. A loop with a `waiting` or `stalled` task
run SHALL keep its slot or worktree (`coding-loop/FR-374`). The watch SHALL
report a slot held longer than the loop's maximum age. `gc --dry-run` SHALL
list what it would return or remove.

#### Scenario: an ended loop frees its slot {#coding-loop/FR-449/S1}
- **GIVEN** a slot held by an ended loop with no waiting run
- **WHEN** `Gc` runs
- **THEN** the slot is free and detached at the base

#### Scenario: a parked run keeps its slot {#coding-loop/FR-449/S2}
- **GIVEN** an ended loop with a `waiting` run in a slot
- **WHEN** `Gc` runs
- **THEN** the slot is still held by that run

### Requirement: `coding-loop/FR-450` - a read-only command that finds the build locked builds privately

A gate command that `.gatehouse.exs` declares read-only and that finds its
checkout's build lock held SHALL run with a private `MIX_BUILD_PATH` copied
from the checkout's `_build/` and SHALL remove it afterwards. A command not
declared read-only SHALL keep the single build and its lock.

#### Scenario: two read-only commands do not wait {#coding-loop/FR-450/S1}
- **GIVEN** one command holding the build lock and a declared read-only command
- **WHEN** the second starts
- **THEN** it starts at once with its own build path and the path is gone when it ends

#### Scenario: a writing command still waits {#coding-loop/FR-450/S2}
- **GIVEN** the same held lock and a command not declared read-only
- **WHEN** it starts
- **THEN** it waits on the lock and uses `_build/`

### Requirement: `coding-loop/FR-451` - every preparation records its cost

Each slot take and each prepush preparation SHALL record a `prepared` event
with `wall_ms`, `cpu_ms`, `source` (`slot`, `seed` or `cold`) and whether the
seed was hit. The loop CLI SHALL print the median and 90th percentile of
`wall_ms` and the hit rate over a window.

#### Scenario: the event carries the cost {#coding-loop/FR-451/S1}
- **GIVEN** a take from a seed with a stubbed clock and CPU reading
- **WHEN** it ends
- **THEN** one `prepared` event holds the wall and CPU times, `source: seed` and the hit

#### Scenario: the CLI prints the rate {#coding-loop/FR-451/S2}
- **GIVEN** 10 events, 9 hits
- **WHEN** the report is asked for
- **THEN** it prints a hit rate of 90 percent and the medians

### Requirement: `coding-loop/FR-2038` - a profile key this loop does not know is ignored, not refused

The refusal of `coding-loop/FR-140` SHALL apply only to a key of the product's `loop:` settings and to a key the loop knows with a value it rejects. A key the running loop knows neither as a host profile key nor as a `loop:` setting SHALL NOT refuse the profile: the loop SHALL ignore it, SHALL log one warning per start naming the key and the profile's path, and `status` SHALL list it under the profile block as ignored. Every other key of the profile SHALL apply as if the ignored key were absent.

#### Scenario: a key from a newer loop {#coding-loop/FR-2038/S1}
- **GIVEN** a host profile holding `lanes: 2` and `future_knob: [every_minutes: 5]`, a key this loop does not know
- **WHEN** `status --json` runs and `watch` starts
- **THEN** both succeed, the profile block reports lanes 2 from the profile and lists `future_knob` as ignored, and the watch log holds one warning naming `future_knob` and the profile's path

#### Scenario: a behaviour key still refuses {#coding-loop/FR-2038/S2}
- **GIVEN** a host profile holding `repairs: 5`, a key of the product's `loop:` settings
- **WHEN** `watch` starts
- **THEN** it refuses, naming `repairs` and the profile's path, as `coding-loop/FR-140/S1` requires, and no run starts

#### Scenario: a known key with a bad value still refuses {#coding-loop/FR-2038/S3}
- **GIVEN** a host profile holding `lanes: "many"`
- **WHEN** `status --json` runs
- **THEN** it refuses, naming `lanes` and the profile's path

### Requirement: `coding-loop/FR-362` - an ask is announced when it is raised

A run that parks with an ask SHALL append an `ask` row to the host verdict
stream within the same second, naming the repository, change, task, run,
addressee and the ask's shape, and an answered or withdrawn ask SHALL append
a `closed` row naming the same run. A row SHALL carry no ask text beyond its
first 200 characters.

#### Scenario: an overflow ask {#coding-loop/FR-362/S1}
- **GIVEN** a run of change X whose task 2.1 parks with an overflow ask
- **WHEN** the run parks
- **THEN** the stream holds an `ask` row for X, task 2.1 and the run, addressed to the orchestrator

#### Scenario: an answer closes it {#coding-loop/FR-362/S2}
- **GIVEN** an open `ask` row for run R
- **WHEN** R is answered
- **THEN** the stream holds a `closed` row for R, and the idle alarm no longer counts it

### Requirement: `coding-loop/FR-363` - a parked task is not run again

A run of a change SHALL not start a session on a task that has a waiting run
of the same change; it SHALL hold the change with the reason "waits on RUN"
and go on with other changes. An ask of the same change, task and shape
raised by another run SHALL be folded into the open inbox item, which SHALL
show how many times it was raised and when last.

#### Scenario: a restart meets a parked task {#coding-loop/FR-363/S1}
- **GIVEN** change X whose task 2.1 has a waiting run R with an overflow ask
- **WHEN** a new loop run that includes X starts
- **THEN** no session starts on X, the run records X as held waiting on R, and the other changes of the run proceed

#### Scenario: a repeat is folded {#coding-loop/FR-363/S2}
- **GIVEN** an open item for X, task 2.1 and an overflow ask, and a run from before this change that raised the same shape again
- **WHEN** the second ask is recorded
- **THEN** the inbox holds one item for it, raised twice, with the later time

#### Scenario: an answered task runs again {#coding-loop/FR-363/S3}
- **GIVEN** the waiting run R of X task 2.1 is answered with "split"
- **WHEN** the next loop run starts
- **THEN** X is not held for R

### Requirement: `coding-loop/FR-364` - rule-shaped asks are answered by the platform

A base-conflict ask SHALL be answered by the platform when every conflicted
path has a merge driver declared in `.gitattributes` or a writer that
regenerates it, or is a lock file that the base changed and the branch did
not: the platform SHALL merge the base into the branch in a throwaway
worktree with those drivers and writers (taking the base's lock file and
refetching dependencies), run the product's commit gate there, and on a
green gate answer the run with the merge commit. A gate that fails, or any
other conflicted path, SHALL leave the ask for its addressee with the
attempt named. Every rule answer SHALL append an audit row naming the rule,
the paths and the merge commit. A base merge whose every conflicted path the
merged tree ignores (build output such as a package's `_build`) SHALL drop
those paths from the index and merge at once in the run, with no ask.

#### Scenario: append-only paths {#coding-loop/FR-364/S1}
- **GIVEN** a base-conflict ask on `docs/measurements.md` and a `CHANGELOG.md`, both with `merge=union`
- **WHEN** the platform reads the ask
- **THEN** it merges, the gate is green, the run is answered with the merge commit, and an audit row names the union rule

#### Scenario: a moved dependency pin {#coding-loop/FR-364/S2}
- **GIVEN** a base-conflict ask only in `mix.lock`, which the base changed and the branch did not
- **WHEN** the platform reads the ask
- **THEN** the merge takes the base's lock, dependencies are refetched, and the run is answered when the gate is green

#### Scenario: a code conflict stays {#coding-loop/FR-364/S3}
- **GIVEN** a base-conflict ask on `lib/lagrange/loop/runner.ex` and `docs/measurements.md`
- **WHEN** the platform reads the ask
- **THEN** it answers nothing, and the item says no rule covers `runner.ex`

#### Scenario: a red gate after a rule merge {#coding-loop/FR-364/S4}
- **GIVEN** a union-only conflict whose merged tree fails the commit gate
- **WHEN** the gate ends
- **THEN** the ask stays open, the item names the merge attempt and the failed step, and the branch is unchanged

#### Scenario: ignored build output {#coding-loop/FR-364/S5}
- **GIVEN** a branch that edited a gitignored build file and a base that stopped tracking it
- **WHEN** the runner merges the base before the next task
- **THEN** the merge drops the file from the index, no ask opens, and the task runs

### Requirement: `coding-loop/FR-1648` - the health pass alerts on a green behind main and on two red nightly proofs

The health pass (`coding-loop/FR-1616`) SHALL, for each loop repository whose mirror holds `refs/heads/green`, find `green:behind:REPO` when `main` is ahead of green and green's committer time is older than 24 hours, naming the green sha, its age and the number of `main` commits behind it. It SHALL find `green:proofs:REPO` when the two newest `green-full` verdict rows of the repository in the host's verdict stream are both `red`, naming both commits, their failed steps and their log paths. A green equal to `main` SHALL never be found on age. An unreadable stream SHALL be `health:unread:verdicts`. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a green eight days behind main {#coding-loop/FR-1648/S1}
- **GIVEN** a bare fixture mirror whose green is committed 8 days before the pass and 40 commits behind main
- **WHEN** the health pass runs
- **THEN** it finds `green:behind:REPO` naming the green sha, `8 days` and `40` commits, and one alert item is open for it

#### Scenario: an old green equal to main {#coding-loop/FR-1648/S2}
- **GIVEN** a fixture mirror whose green equals main and is committed 8 days before the pass
- **WHEN** the health pass runs
- **THEN** it finds no `green:` finding

#### Scenario: two red nightly proofs in a row {#coding-loop/FR-1648/S3}
- **GIVEN** a fixture stream whose two newest `green-full` verdict rows of the repository are red, one with exit 124
- **WHEN** the health pass runs
- **THEN** it finds `green:proofs:REPO` naming both commits, their failed steps and their logs; a stream whose newest row is green, or that holds one red row only, gives none

#### Scenario: a passing proof resolves both alerts {#coding-loop/FR-1648/S4}
- **GIVEN** open `green:behind:REPO` and `green:proofs:REPO` alerts, then a `green` row and green moved to main
- **WHEN** the health pass runs again
- **THEN** both alerts are resolved

### Requirement: `coding-loop/FR-1590` - a memory-thrash red is classed harness and skips the culprit search

A red train run whose failures are all ExUnit timeouts or `DBConnection` checkout errors, over at least 3 shards and 5 test files, while the seat's memory pressure (`full avg60`) over the run's last 10 minutes was at or over the `harness_pressure` bound (30% when unset), SHALL be classed `harness`. The culprit search SHALL NOT run for it. It SHALL be rerun once after the seat is admitted again, recorded with its failure counts and the pressure reading, and its entries SHALL NOT be held. A run with a failure that is neither a timeout nor a checkout error, or any VM-ceiling halt (status 137 with the ceiling line), SHALL keep its `real` class.

#### Scenario: thrash timeouts over many shards are harness {#coding-loop/FR-1590/S1}
- **GIVEN** a red run with 56 timeout and checkout failures over 19 files in 8 shards and `full avg60` 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness`, no culprit search starts, the entries are not held and one rerun is queued

#### Scenario: the same failures on a calm seat stay real {#coding-loop/FR-1590/S2}
- **GIVEN** the failures of S1 and `full avg60` 2%
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: one assertion failure keeps the red real {#coding-loop/FR-1590/S3}
- **GIVEN** the setting of S1 plus one assertion failure in another file
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: a ceiling halt is never harness {#coding-loop/FR-1590/S4}
- **GIVEN** a halt with status 137 and the ceiling line under pressure 48%
- **WHEN** the queue classes the run
- **THEN** the class is `real`

#### Scenario: a second harness red is held for a person {#coding-loop/FR-1590/S5}
- **GIVEN** the rerun of S1 ending harness again
- **WHEN** the queue judges it
- **THEN** it is held with the evidence and no third run is queued

### Requirement: `coding-loop/FR-1625` - a change may name its expected effect and when to check it

A change's `.openspec.yaml` MAY carry `effect:` with the keys `metric`, `op` (one of `<`, `<=`, `>`, `>=`), `value` (a number), `after` (a duration such as `2h`, at most `48h`) and `source` (`vitals:FIGURE`, `land_log:FIGURE` or `command:NAME`). `openspec.check` SHALL report an `effect` whose `metric` differs from the change's `metric:` line, whose `op` or `value` is not of the forms above, whose `after` is over 48 h, or whose `source` names a figure or command the platform does not declare (a `command:` source SHALL be declared under the host profile's `effect_commands:`).

#### Scenario: a valid effect passes {#coding-loop/FR-1625/S1}
- **GIVEN** a change with `metric: gate_minutes lower` and `effect: {metric: gate_minutes, op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}`
- **WHEN** `openspec.check` runs
- **THEN** it reports nothing for the change

#### Scenario: a mismatched or undeclared effect is reported {#coding-loop/FR-1625/S2}
- **GIVEN** one change whose effect names metric `x` while its `metric:` line names `y`, and another whose source is `command:free_mem` with no such declared command, and a third with `after: "72h"`
- **WHEN** `openspec.check` runs
- **THEN** it reports each, naming the change and the key

### Requirement: `coding-loop/FR-1626` - the watch checks a landed change's effect at its due time and names a miss

When a change with an `effect` lands on the base, the watch SHALL record an `effect` plan entry due `after` past the landing's time. At the first tick at or after the due time it SHALL read the source once and SHALL write one `effect` row with the change, the expected `op value`, the value read and the outcome: `met` when the value read satisfies `op value`, `missed` when it does not, `unmeasured` with the reason when the source gives no value. `missed` and `unmeasured` SHALL open one inbox item `effect:CHANGE` for the orchestrator naming both values; `met` SHALL open none. An entry SHALL be checked once.

#### Scenario: a met effect is recorded and opens nothing {#coding-loop/FR-1626/S1}
- **GIVEN** a change landed at T with `effect: {op: "<", value: 30, after: "2h", source: "land_log:train_minutes"}` and a fake land log giving 25
- **WHEN** ticks run at T plus 1 h and T plus 2 h
- **THEN** the first tick writes nothing, the second writes one `effect` row `met` with 25, and no item opens

#### Scenario: a missed effect opens one item {#coding-loop/FR-1626/S2}
- **GIVEN** the change of S1 and a land log giving 41
- **WHEN** two ticks run after the due time
- **THEN** one `effect` row `missed` with 41 exists and one item `effect:CHANGE` names `< 30` and 41

#### Scenario: an unreadable source is unmeasured {#coding-loop/FR-1626/S3}
- **GIVEN** a change whose source command exits non-zero
- **WHEN** a tick runs after the due time
- **THEN** one row `unmeasured` names the exit, and one item opens

### Requirement: `coding-loop/FR-1627` - a hook-refused commit of a run behind its base is merged and committed again by rule

When the repository's hook refuses a loop run's commit and the base branch's head differs from the base the run started on, the runner SHALL merge the current base into the run's worktree holding the checked tree, with the repository's merge drivers, and SHALL run the commit through the hook once more. When that commit passes, the runner SHALL record a rule answer of kind `base_merged_commit` with an audit row naming the old and new base and the first refusal, and SHALL resume the run with no ask. When the merge leaves a conflict, or the second commit is refused, the runner SHALL park the run as `coding-loop/FR-606` says, with an ask naming both refusals or the conflicting paths. When the base has not moved, the runner SHALL park the run as today. `loop: [refused_commit_rule: false]` SHALL turn the rule off.

#### Scenario: a refusal fixed by main resumes the run {#coding-loop/FR-1627/S1}
- **GIVEN** a run started on base A, a hook that refuses a tree lacking file `fix.txt`, and the base moved to B which adds `fix.txt`
- **WHEN** the run commits its task
- **THEN** the run's branch holds a merge of B and the task's commit, the audit row names `base_merged_commit`, A, B and the first refusal, and the run is not waiting

#### Scenario: a second refusal parks with both reasons {#coding-loop/FR-1627/S2}
- **GIVEN** the setup of S1 where B does not add `fix.txt`
- **WHEN** the run commits its task
- **THEN** the run is waiting with an ask naming both refusals, and its kept tree is the merged one

#### Scenario: an unmoved base parks as before {#coding-loop/FR-1627/S3}
- **GIVEN** a run on base A, the base still at A, and a hook that refuses
- **WHEN** the run commits its task
- **THEN** the run waits with the refusal ask of `coding-loop/FR-606` and no merge commit exists

### Requirement: `coding-loop/FR-1628` - `answer` and `decide` take a loop id or a change name for its one waiting run

When the target id given to `mix lagrange.loop answer ID TEXT` or `decide ID` names no run, the command SHALL look the id up as a loop id prefix, then as a change name. With exactly one waiting run found, it SHALL act on that run and print the run id it used; with several it SHALL refuse, changing nothing, and list their run ids; with none it SHALL refuse naming the loop or change and saying that nothing waits. A run id SHALL keep its meaning.

#### Scenario: a loop id with one waiting run is answered {#coding-loop/FR-1628/S1}
- **GIVEN** loop `f893bc41` with one waiting run R
- **WHEN** `answer f893bc41 "merge main and continue" --by orchestrator` runs
- **THEN** R is answered with that text and the output names R

#### Scenario: several waiting runs are listed, not guessed {#coding-loop/FR-1628/S2}
- **GIVEN** change `c1` with waiting runs R1 and R2
- **WHEN** `answer c1 "x"` runs
- **THEN** it exits non-zero listing R1 and R2, and neither run changed

### Requirement: `coding-loop/FR-968` - a routed green precommit is recorded for the tree it proved

When `Gatehouse.HeavyRun.Remote` runs `precommit` attached on a seat for a clean HEAD, and the seat's end line names exit 0 and the tree of that HEAD, it SHALL record a `precommit` verdict `ok` for that tree in the worktree, naming the seat and the run id. A red, lost or other-tree end SHALL record nothing.

#### Scenario: a green seat run records the tree {#coding-loop/FR-968/S1}
- **GIVEN** a clean HEAD with tree T and a seat that ends `lane-gate: run R of REPO, gate precommit, tree T, exit 0`
- **WHEN** the routed precommit returns
- **THEN** `Gatehouse.Verdicts.fetch(root, T, "precommit")` has status `ok`, the seat's name and R

#### Scenario: another tree records nothing {#coding-loop/FR-968/S2}
- **GIVEN** the HEAD of S1 and a seat that ends `tree U, exit 0` with U not T
- **WHEN** the routed precommit returns
- **THEN** no precommit verdict is recorded for T

### Requirement: `coding-loop/FR-884` - a turn held by the load bound says so

When `LoadAdmission.admit?/3` does not admit a run's turn, the run SHALL
record a `turn_waiting` event with `source` `load`, the load and the bound,
the first time and again each 30 min the turn stays held.

#### Scenario: the first refusal and each half hour are recorded {#coding-loop/FR-884/S1}
- **GIVEN** a scripted load reader over the bound and a scripted clock
- **WHEN** a turn is held for 65 min
- **THEN** the run holds exactly 3 `turn_waiting` events with `source` `load`

### Requirement: `coding-loop/FR-885` - the load wait has an end that needs no answer

A turn held for load longer than `load_wait` seconds (default 7200) SHALL
end its run `waiting` with reason `load`, keeping the task's diff as a
park does, and SHALL open no ask. The watch SHALL start that run again,
from its kept diff, once no `load:` hold stands.

#### Scenario: a long load wait ends the run without an ask {#coding-loop/FR-885/S1}
- **GIVEN** `load_wait` 60 and a load reader over the bound
- **WHEN** a turn waits 61 s
- **THEN** the run ends `waiting` with reason `load` and no ask item is open for it

#### Scenario: the watch restarts it when the hold lifts {#coding-loop/FR-885/S2}
- **GIVEN** the run of S1 and the load hold lifted
- **WHEN** the watch ticks
- **THEN** the run is started again from its kept diff and no person or orchestrator act is recorded

### Requirement: `coding-loop/FR-886` - a live run with no event for an hour is flagged

The watch SHALL open one `silent` notice for the orchestrator for each live
loop whose last event is older than `silent_after` seconds (default 3600),
naming the last event's kind, its age and every active hold whose target
the run's turns or slot wait on. The notice SHALL close when the run
records its next event.

#### Scenario: a silent run is flagged once {#coding-loop/FR-886/S1}
- **GIVEN** a live loop whose last event is 61 min old and an active `load:` hold
- **WHEN** the watch ticks twice
- **THEN** one open `silent` notice names the event kind, `61 min` and the `load:` hold

#### Scenario: the notice closes on the next event {#coding-loop/FR-886/S2}
- **GIVEN** the notice of S1
- **WHEN** the run records an event and the watch ticks
- **THEN** the notice is closed

### Requirement: `coding-loop/FR-2070` - a superseded failed landing leaves the queue

The watch SHALL take out of the land queue each entry whose newest landing outcome failed and that no waiting hand-off (`coding-loop/FR-155`) names, SHALL remove its lane and SHALL keep its branch. An entry under the train's intake prefix SHALL be left to the intake.

#### Scenario: a failed entry a newer hand-off of its change took over leaves the queue {#coding-loop/FR-2070/S1}
- **GIVEN** a queued hand-off whose lane is gone and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the land queue is empty

### Requirement: `coding-loop/FR-1992` - a run whose owner is gone frees its slot in one tick

At each tick the watch SHALL end a live loop whose recorded unit is not active, or whose recorded process is gone, as `coding-loop/FR-301` ends an orphan: `failed`, with its `finished_at` and an `orphaned` event. In the same tick its open task run SHALL keep its tree under the run's ref and park on the orphan ask of `coding-loop/FR-381`, and its slot SHALL go back to the pool, so the slot line of `coding-loop/FR-588` counts it as no holder.

#### Scenario: a slot holder whose unit stopped {#coding-loop/FR-1992/S1}
- **GIVEN** a live loop holding the one slot of its pool, whose unit is not active, with an open task run and an uncommitted file in the slot
- **WHEN** the watch ticks
- **THEN** the loop ends failed with `finished_at` and an `orphaned` event, the run waits with the file kept under its ref, the slot has no owner, and the pool counts one free slot and no running holder

### Requirement: `coding-loop/FR-1993` - the load hold excuses a silent run only up to the silence bound

A live run unit whose control group holds no process but the VM's, and whose loop recorded nothing for longer than both `limit_wait` and `silent_stop_after` seconds, SHALL be stopped as `coding-loop/FR-1963` stops a silent run while a `load:` hold stands. Its `unit_stopped` event SHALL name the silence bound, and its loop SHALL end failed with an `orphaned` event. A wait on the usage limit whose `limit_until` is ahead SHALL still excuse it. `silent_stop_after:` SHALL default to four times `limit_wait`, and `false` SHALL turn the bound off.

#### Scenario: a silent run under the load hold ends past the bound {#coding-loop/FR-1993/S1}
- **GIVEN** a live run unit holding a slot, its loop silent past `limit_wait` and `silent_stop_after`, no agent process, and an active `load:` hold
- **WHEN** the watch ticks in the unit start mode
- **THEN** the unit is stopped, `unit_stopped` names the silence bound and the load hold, the loop ends failed with an `orphaned` event, its run waits and its slot is free

#### Scenario: inside the bound the load hold still excuses it {#coding-loop/FR-1993/S2}
- **GIVEN** the same run with `silent_stop_after: 3600`
- **WHEN** the watch ticks in the unit start mode
- **THEN** the unit is not stopped, the loop stays live and no `run_ended` item opens

#### Scenario: the bound derives from `limit_wait` {#coding-loop/FR-1993/S3}
- **GIVEN** `silent_stop_after` unset with `limit_wait` 1800 and 600, set to 900, and `false`
- **WHEN** the bound is read
- **THEN** it is 7200, 2400, 900 and none

### Requirement: `coding-loop/FR-2046` - each run the watch ends alerts the orchestrator

Each loop the watch ends by `coding-loop/FR-301`, `coding-loop/FR-1963` or `coding-loop/FR-1993` SHALL open one orchestrator item of kind `run_ended`, keyed `run_ended:<loop id>`. The item SHALL name the run's short id and the reason (the unit not active, the process gone, the key lapsed, or the silence), say that its work is kept under the run's ref, and name `mix lagrange.loop log <run>` as evidence.

#### Scenario: one item per ended run {#coding-loop/FR-2046/S1}
- **GIVEN** a live loop whose unit `lagrange-loop-<id>` is not active
- **WHEN** the watch ticks twice
- **THEN** one open `run_ended` item exists for the orchestrator, keyed `run_ended:<loop id>`, naming `run <id>`, `lagrange-loop-<id> is not active` and that its work is kept

### Requirement: `coding-loop/FR-2047` - a slot that is no git worktree is set aside, never stops the watch

When the watch gives a slot back to its pool and the slot's directory is not a git worktree (it has no `.git`), the watch SHALL move the directory aside within the pool directory, keeping its files, SHALL free the slot, SHALL record a `slot_broken` event and SHALL open one orchestrator item of kind `slot_broken` naming the slot and where its files are kept. A slot whose return raises SHALL be set aside the same way. The watch SHALL go on with the other slots in the same tick, so one bad slot never stops the loop service.

#### Scenario: a half-removed slot beside a good one {#coding-loop/FR-2047/S1}
- **GIVEN** a pool of two slots: one held by a loop parked on an ask whose directory holds files and `_build` but no `.git`, and one held by an ended loop that is a git worktree
- **WHEN** the watch ticks
- **THEN** the first directory is moved aside with its files, both slots have no owner, the pool counts two free slots, and one `slot_broken` item names the slot as no git worktree and the place its files are kept

### Requirement: `coding-loop/FR-891` - a product names its own person-task markers

The loop's task reader SHALL treat a task whose line or notes contain one
of the literal markers listed in the product's `.gatehouse.exs`
`openspec: [person_markers: [...]]` as attended, exactly as it treats a
`{person: ...}` marker, and `mix gatehouse.needs_person --migrate` SHALL
rewrite such a marker to `{person: person/<file>}` as it rewrites the
legacy forms.

#### Scenario: a product marker makes a task attended {#coding-loop/FR-891/S1}
- **GIVEN** `person_markers: ["PERSON-COMMIT"]` and an open task `2.4 Lower the baseline (PERSON-COMMIT)`
- **WHEN** the loop reads the change's tasks
- **THEN** task 2.4 carries the reason `attended: a person does this task, not the unattended loop`

#### Scenario: no setting keeps today's reading {#coding-loop/FR-891/S2}
- **GIVEN** no `person_markers` and the task of S1
- **WHEN** the loop reads the change's tasks
- **THEN** task 2.4 is not attended

#### Scenario: the migration rewrites the product marker {#coding-loop/FR-891/S3}
- **GIVEN** the setting and task of S1
- **WHEN** `mix gatehouse.needs_person --migrate --write` runs
- **THEN** the task line carries `{person: person/<file>}` and no `PERSON-COMMIT`

### Requirement: `coding-loop/FR-1922` - a new turn waits while this machine pages

Before it takes a turn slot, every loop turn (coder, reviewer and planner) SHALL ask `Lagrange.Loop.Room` whether this machine has room, and SHALL wait while a page was swapped out over one second and the memory pressure `some avg60` is at or over 5, or cannot be read. Pages swapped out under a lower pressure SHALL hold no turn: they are cold, and nothing stalls on memory. Neither the load nor the check seats SHALL hold a start: no `load_per_core` bound, no halving while a proof runs or a heavy run is aged, no check seat asked. While a turn waits, status SHALL show the hold `load:<turns dir>` with the swap growth, and the hold SHALL lift once the swap stops growing or the pressure falls under 5. Running turns SHALL NOT be stopped.

#### Scenario: swap growth stops starts, load does not {#coding-loop/FR-1922/S1}
- **GIVEN** 4 cores at load 5.0 with no swap growth, or load 1.0 with 12 pages swapped out in the second read and no pressure to read
- **WHEN** a turn asks to start
- **THEN** the first starts and status shows no load wait; the second waits, status says `waiting: 12 pages swapped out in 1 s`, and it starts once the swap stops growing

#### Scenario: the room asks no check seat and reads no load {#coding-loop/FR-1922/S2}
- **GIVEN** a machine at load 0.5 reading 2 pages swapped out and no memory pressure
- **WHEN** a turn asks the room
- **THEN** the room answers `waiting: 2 pages swapped out in 1 s`, naming neither the load nor a check seat

#### Scenario: cold pages swapped out hold no turn {#coding-loop/FR-1922/S3}
- **GIVEN** 1416 pages swapped out in the second read
- **WHEN** a turn asks the room at memory pressure 1.26, 4.99, 5.0 and 12.4, and once with none to read
- **THEN** it starts at 1.26 and 4.99, and waits at 5.0, at 12.4 and without a reading

### Requirement: `coding-loop/FR-1923` - the number of accounts never changes how many turns start

An account of the pool (`coding-loop/FR-240`) SHALL only be the sign-in a turn runs on: the turn SHALL take the signed-in, unheld account with the fewest running turns. No account SHALL cap its turns, and no count of accounts SHALL enter any limit; an account row of the host profile naming `turns:` SHALL load with the key ignored and a warning naming its row, and the `loop_host` role SHALL neither write such a key nor set a turn limit from the rows. A held, limited or signed-out account SHALL be skipped and SHALL NOT lower the number of turns that start. When no account may take the turn, the turn SHALL wait and say so once (`coding-loop/FR-013`).

#### Scenario: one account or two start alike {#coding-loop/FR-1923/S1}
- **GIVEN** a pool of one account and a pool of two on an idle machine, and a host profile whose row names `turns: 1`
- **WHEN** five turns ask to start on each pool, and then three more on each with the load at the cores
- **THEN** the profile naming `turns` loads with a warning naming its row, and the role renders rows without `turns`; five turns run on each pool, the two-account pool on both accounts; then none starts on either

#### Scenario: a held account is skipped and the count holds {#coding-loop/FR-1923/S2}
- **GIVEN** a pool of two accounts, the first held for quota
- **WHEN** four turns ask to start on an idle machine
- **THEN** all four run, each on the second account

### Requirement: `coding-loop/FR-419` - the loop starts gate VMs and coder turns on their seat's share

The loop SHALL start each gate check's `mix gatehouse.run` and each coder
turn with `GATEHOUSE_SEATS` set to the machine's limit of turns at once
and with `ERL_AFLAGS` holding the flags `testing/FR-1284` gives for one
unit, so the gate VM, its child VMs and every VM the coder starts from its
shell run on the seat's share. A value the loop's own environment already
sets SHALL be kept, and `GATEHOUSE_VM_SCHEDULERS=off` in that environment
SHALL leave `+S` out.

#### Scenario: a gate check and a turn carry the share {#coding-loop/FR-419/S1}
- **GIVEN** 16 online schedulers and a limit of 32 turns at once
- **WHEN** the loop runs a gate check through a stand-in `mix` and a turn through a stand-in agent CLI, each printing its environment
- **THEN** both print `GATEHOUSE_SEATS=32` and an `ERL_AFLAGS` holding `+S 2:2` and the busy-wait flags

#### Scenario: the off switch reaches the gate and the turn {#coding-loop/FR-419/S2}
- **GIVEN** `GATEHOUSE_VM_SCHEDULERS=off` in the loop's environment
- **WHEN** the loop runs the same gate check and turn
- **THEN** both print the busy-wait flags and no `+S`
