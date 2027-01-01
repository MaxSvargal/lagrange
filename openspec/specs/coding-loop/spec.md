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
started or resumed, a coder turn ended (its weighted tokens of
`coding-loop/FR-453` and its peak context, or unknown when the CLI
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

#### Scenario: a cache-heavy turn's line {#coding-loop/FR-236/S4}
- **GIVEN** a coder `turn` event with input 400, cache creation 140000, cache read 17930000, output 20000, `weighted` 2068400 and `turn_peak` 160002
- **WHEN** its progress line is made
- **THEN** the line is `  coder turn ended: 2068400 weighted tokens, peak context 160002`

#### Scenario: a turn event recorded before the weights {#coding-loop/FR-236/S5}
- **GIVEN** a coder `turn` event with input 1000, cache creation 2000, cache read 100000, output 3000, `turn_peak` 103000 and no `weighted`
- **WHEN** its progress line is made
- **THEN** the line is `  coder turn ended: 28500 weighted tokens, peak context 103000`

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

Over the last `cost_window` (default 10) tasks of a stream that converged or that a coder parked (`coding-loop/FR-1944`), the loop SHALL pause the stream when the median tokens per converged task exceeds `cost_ceiling`. When the share of parked tasks exceeds `park_ceiling` (default 0.3), the loop SHALL open one fix item `stream:park:<name>` naming the share and its ceiling (`coding-loop/FR-1958`), SHALL place no hold and SHALL keep starting every change of the stream. A change with no `stream:` SHALL be a stream of its own. `cost_ceiling` SHALL have no default; unset, only the parked share is read. A paused stream SHALL be held (`coding-loop/FR-011`) naming the number and its ceiling, the watch SHALL start nothing in it, and only a person's `resume --stream NAME` SHALL lift it.

#### Scenario: an expensive stream {#coding-loop/FR-031/S1}
- **GIVEN** `cost_ceiling: 400000` and a stream whose last ten converged tasks have a median of 520000 tokens
- **WHEN** the watch reads the base
- **THEN** the stream is held naming 520000 and 400000, and other streams still start

#### Scenario: a stream that parks {#coding-loop/FR-031/S2}
- **GIVEN** a stream whose last ten tasks hold four that a coder parked
- **WHEN** the watch reads the base
- **THEN** no hold is placed, one fix item `stream:park:<name>` names 0.4 and 0.3, and the stream's changes still start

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

When a session's context passes `loop: [soft_share:]` (default 0.55) of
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

When a loop starts with no base given, or with the base `main` or `origin/main`, and the checkout has `refs/remotes/origin/green` whose `openspec/changes/<change>` is the same as on that base for every change the loop runs and for every change their `depends_on` on the base names, a number naming each change whose id starts with it and `-`, the runner SHALL cut the loop's branches from `origin/green` and SHALL run the preflight of `coding-loop/FR-021` on `origin/green`, so `coding-loop/FR-239` finds it proven and no loop proves main itself. While a loop started from `origin/green`, the merge of a moved base before a turn (`coding-loop/FR-253`) SHALL merge `origin/green`, not the base, so a coder works only on proven commits; the base comes in when the loop lands, which rebases onto it and grades the result. The loop SHALL land on and diff against the base as before. A base given other than `main` or `origin/main`, a checkout without `origin/green`, or a change or a dependency that differs on `origin/green` SHALL leave the base as given.

#### Scenario: a loop on main starts from green {#coding-loop/FR-261/S1}
- **GIVEN** a checkout whose `main` is one commit ahead of `refs/remotes/origin/green` and whose change is the same on both
- **WHEN** a loop starts on the change with no base given, and another with the base `main`
- **THEN** each prints that `origin/green` is already proven by green and calls no finish gate in its preflight; given the base as the commit of `main`, or with the change edited on `main` only, the preflight calls the finish gate

#### Scenario: a loop from green brings green, not main {#coding-loop/FR-261/S2}
- **GIVEN** a loop of two tasks started from `origin/green` while `main` is ahead of it
- **WHEN** a commit lands on `main` during the first task, and in a second run `origin/green` also moves to it
- **THEN** the second task's turn sees neither commit of `main` and no base merge is recorded; in the second run it sees both, and the base merge names `origin/green`

#### Scenario: a dependency archived on main since green keeps main {#coding-loop/FR-261/S3}
- **GIVEN** open change 12-ledger with a task on `lib/b/ledger.ex`, change c depending on it with a task on the same file, and `origin/green` at main
- **WHEN** c's loop starts with the dependency named `12-ledger` or `12` and archived on main after green, or open, or the dependency named `99-gone`, which names no change
- **THEN** the archived dependency starts from `main` and holds no task; the open one starts from `origin/green` and holds c's task as held by its dependency 12-ledger, which has not landed; the dangling one starts from `origin/green` and holds nothing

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

`mix gatehouse.lane.done NAME|PATH [--branch BRANCH]` SHALL remove the
worktree `mix gatehouse.lane.new NAME` made (or the one at PATH) and its
branch (`lane/NAME` unless `--branch` names another) only when the branch
is an ancestor of the local `origin/main`. Otherwise it SHALL name the
branch's commits `origin/main` lacks and remove nothing. A worktree with
uncommitted files SHALL be kept, and the command SHALL exit 1 naming each
unclean path. It SHALL never pass `--force` to `git worktree remove`.
When neither the worktree nor the branch exists it SHALL exit 0 printing
that the lane is already removed.

#### Scenario: a merged lane is removed {#coding-loop/FR-257/S1}
- **WHEN** `lane/one` is an ancestor of `origin/main` and the command runs for `one`
- **THEN** its worktree and branch are gone and other lanes are untouched

#### Scenario: an unmerged lane is refused {#coding-loop/FR-257/S2}
- **WHEN** `lane/two` has a commit `origin/main` lacks and the command runs for `two`
- **THEN** it fails naming that commit, and the worktree and branch remain

#### Scenario: uncommitted work is named and kept {#coding-loop/FR-257/S3}
- **GIVEN** a landed lane whose worktree holds an untracked, not ignored `lib/new.ex`, and a `git` that records its argument lists
- **WHEN** `mix gatehouse.lane.done C` runs
- **THEN** it exits 1 naming `lib/new.ex`, the file remains, and no recorded call holds `--force`

#### Scenario: a lane is removed by its path {#coding-loop/FR-257/S4}
- **GIVEN** a clean landed lane at a path P outside the default lanes directory
- **WHEN** `mix gatehouse.lane.done P` runs
- **THEN** it exits 0 and the worktree at P and its branch are gone

#### Scenario: already removed {#coding-loop/FR-257/S5}
- **GIVEN** no worktree and no branch for the lane C
- **WHEN** `mix gatehouse.lane.done C` runs
- **THEN** it exits 0 and prints that the lane is already removed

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
change weighed more than `change_spend` (default 72) times
`session_tokens` in weighted tokens (`coding-loop/FR-453`) since its
last closed task, landing or the last lift of its hold, the loop SHALL
place the hold `change:<id>`, open one alert, and start no turn of the
change until `mix lagrange.loop resume --change NAME` lifts it.

#### Scenario: ten parks of one task in ten runs {#coding-loop/FR-282/S1}
- **GIVEN** a change without `stream:` whose task `plan` parked in ten task runs
- **WHEN** the watch ticks
- **THEN** the change's stream is held naming its parked share

#### Scenario: a change over its spend {#coding-loop/FR-282/S2}
- **GIVEN** `session_tokens: 220000`, `change_spend: 3` and turns of change C that weighed 700000 tokens since its last closed task
- **WHEN** the watch ticks and a loop of C reaches its next turn
- **THEN** the hold `change:C` stands with one alert naming 700000 and 660000, the tick does not start C, and the loop parks C's task without a turn

#### Scenario: cache re-reads do not hold a change {#coding-loop/FR-282/S3}
- **GIVEN** default settings and turns of change C that read 120000000 cache tokens, created 1000000 and wrote 200000 output tokens since its last closed task
- **WHEN** the watch ticks
- **THEN** no hold `change:C` stands and the tick starts C, its turns weighing 14250000 of 15840000

#### Scenario: a change over its weighted spend {#coding-loop/FR-282/S4}
- **GIVEN** default settings and turns of change C that read 130000000 cache tokens, created 1200000 and wrote 300000 output tokens since its last closed task
- **WHEN** the watch ticks
- **THEN** the hold `change:C` stands with one alert naming 16000000 and 15840000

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

A turn SHALL halt once the weighted tokens (`coding-loop/FR-453`) of
its session's calls, each call counted once by `coding-loop/FR-376`,
sum to `session_spend` (default 18) times `session_tokens`. Unless
`coding-loop/FR-377` continues the task, the task SHALL park `blocked`
with an ask that names the sum and the cap.

#### Scenario: a session over its total {#coding-loop/FR-285/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2` and `repairs: 0`
- **WHEN** a turn's calls of 90000 input tokens each sum past 200000
- **THEN** the turn halts at its third call and the run parks blocked naming the total and 200000

#### Scenario: a long healthy session passes {#coding-loop/FR-285/S2}
- **GIVEN** default settings and a fake agent of 200 calls, call k reporting 2 input, 700 cache-creation, 20000 + 700 x (k - 1) cache-read and 100 output tokens, with a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted, the task closes, and its `turn` event holds `weighted` 2068400 and `turn_peak` 160002, though its calls' contexts sum to 18070400

#### Scenario: a runaway session halts {#coding-loop/FR-285/S3}
- **GIVEN** default settings and a fake agent of 400 calls that writes no file, each call reporting 2 input, 400 cache-creation, 100000 cache-read and 100 output tokens
- **WHEN** a coder turn runs
- **THEN** the turn halts at its 360th call, its overflow event has kind `total` and outcome `blocked`, and the ask names 3960720 and 3960000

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
the previous reading. A host without a steal column SHALL read steal 0. A bound
per core SHALL be held on the cores that are left, the cores times one less the
steal share and at least one, against the load as it is read. The load SHALL
hold no turn (`coding-loop/FR-1922`). `load_per_core` SHALL be one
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

#### Scenario: a stolen core is no free one {#coding-loop/FR-523/S3}
- **GIVEN** 64 cores, load 40, steal 0.5 and a bound of 1.0 per core
- **WHEN** the load is held against the bound
- **THEN** the bound is 32 and the load is over it; with steal 0 the bound is 64 and it is not. A gate route with a floor counts the same cores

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
`capped` for exit 75, `harness` for environment kind `harness` or for a run
whose class by `coding-loop/FR-1925` is `harness`,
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

#### Scenario: a harness-class red is a harness outcome {#coding-loop/FR-527/S4}
- **GIVEN** a gate run that exited 124 on wall time, whose check has no environment kind and whose class by `coding-loop/FR-1925` is `harness`
- **WHEN** its outcome is read
- **THEN** it is `harness`, and `status` and `metrics --gate-time` give it the same hours under `harness`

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

A task line of `tasks.md` that carries `{tier: mechanical}` SHALL launch on the `mechanical` entry of `coding-loop/FR-2157`, `"haiku"` by default, or on `loop: [models: [mechanical:]]` when the product sets it, whatever the account window holds. When its check has failed twice, its next turn SHALL launch one tier up, on the `standard` entry of `coding-loop/FR-2157`. The launch record SHALL name the model of each turn. A task without the marker SHALL launch as before, and `coding-loop/FR-1877` SHALL still apply to it.

#### Scenario: a marked task on sonnet {#coding-loop/FR-1952/S1}
- **GIVEN** a change with task 1.1 marked `{tier: mechanical}` and task 1.2 unmarked, `models: [coder: "opus", mechanical: "sonnet"]`
- **WHEN** the loop launches both
- **THEN** 1.1's launch record names `sonnet` and 1.2's names `opus`

#### Scenario: two failed checks move it to the coder model {#coding-loop/FR-1952/S2}
- **GIVEN** task 1.1 of S1 whose check fails twice, and `tiers: [standard: [model: "opus"]]`
- **WHEN** the loop launches its third turn
- **THEN** the turn runs on `opus`, the `standard` entry, and the record names both models

#### Scenario: haiku by default {#coding-loop/FR-1952/S3}
- **GIVEN** a task marked `{tier: mechanical}` and no `models: [mechanical:]` setting
- **WHEN** the loop launches it
- **THEN** its launch record names `haiku`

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
`batch_tasks` 6, `soft_share` 0.55, the models per blast radius of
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
SHALL drop its oldest rows and end with `+N more: <command>`, except the
critical items, the items that wait and the open `plan` entries, which
SHALL be grouped: the critical by the class of their key, the waiting by
addressee and kind, each group with its newest rows cut to one line and a
`+N more` line that counts the others and names the command that lists
them. An idle host, then what a person is asked, then the critical alerts
SHALL come first, and the `hold-expired:` items last with one row for all.
A line outside the hashed body SHALL name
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
- **THEN** the body is within the cap, the newest rows of each group are printed, and the rows shown and the count of its `+N more` line add up to every item

#### Scenario: the ledger refuses what is not a pointer {#coding-loop/FR-196/S7}
- **WHEN** `ledger put` is given kind `notes`, then state `finished` for a `lane`, then a text of 281 characters, then an edit of an existing `decision`
- **THEN** each is refused, the first three naming the kind, the state and the limit of 280, and the fourth naming the decision as unchangeable

#### Scenario: lane mode needs no runner {#coding-loop/FR-196/S8}
- **GIVEN** a database created by `setup` with no loop run and three `lane` entries and one `merge` entry
- **WHEN** `brief --orchestrator` runs
- **THEN** it prints the lanes and the merge queue from the ledger and an empty loops section

#### Scenario: hundreds of waiting items {#coding-loop/FR-196/S9}
- **GIVEN** 65 `hold-expired:` items, one other critical item, 200 questions for a person, 234 reviews for the orchestrator and the default `brief_bytes`
- **WHEN** `brief --orchestrator` runs twice
- **THEN** both bodies are byte-equal and within 8192 bytes, the other critical item is the first row of the critical section, the person's questions stand before the orchestrator's reviews, and each group's rows and `+N more` count add up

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
plugin's hook SHALL, in an orchestrator client session (one that has run
`brief --orchestrator`, or one `coding-loop/FR-10305` registered), raise the compaction and context triggers as additional context once per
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
- **THEN** it answers `due: none`, and the hook adds no hand-off trigger (a compaction still re-orients a client, `coding-loop/FR-10306`)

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
seed of the new key when it is absent, one writer per key and one build per
scratch checkout at a time. A new key's build SHALL start from the `deps/`
and `_build` of the newest whole seed its scratch checkout built: when the
scratch no longer holds them it SHALL copy them from that seed first, and
when the dependency-naming config files equal that seed's it SHALL compile
only the dependencies Mix finds stale (`mix deps.loadpaths`), else every
dependency (`mix deps.compile`). The build SHALL record its `wall_ms` and
`cpu_ms` in its `prepared` event (`coding-loop/FR-1633`). The host SHALL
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

#### Scenario: a new key starts from the newest seed {#coding-loop/FR-446/S4}
- **GIVEN** a whole seed of a product with one package, a scratch checkout since removed, and a base commit that changes one dependency's version in `mix.lock`
- **WHEN** the watch builds the new key's seed with a stub `mix`
- **THEN** the package ran `mix deps.loadpaths`, no dependency compiled again, the new seed holds the package's dependency build, the old seed is still whole, and the `prepared` event names the old key as the one it started from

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

The watch SHALL take out of the land queue each entry whose newest landing outcome failed and that no waiting hand-off (`coding-loop/FR-155`) names, SHALL remove its lane and SHALL keep its branch. An entry under the train's intake prefix SHALL be left to the intake. An entry whose recorded owner is a live process SHALL stay in the queue with its lane: its lane is the slot of the run that lands one task (`coding-loop/FR-10309`), and that run settles it.

#### Scenario: a failed entry a newer hand-off of its change took over leaves the queue {#coding-loop/FR-2070/S1}
- **GIVEN** a queued hand-off whose lane is gone and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the land queue is empty

#### Scenario: a failed entry whose run still lives {#coding-loop/FR-2070/S2}
- **GIVEN** a queued entry that names a live process as its owner and whose landing failed, and a newer hand-off of the same change
- **WHEN** the watch settles the hand-offs
- **THEN** the entry stays in the land queue and its lane stays on disk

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

Each loop the watch ends by `coding-loop/FR-301`, `coding-loop/FR-1963` or `coding-loop/FR-1993` SHALL raise the one orchestrator item of kind `run_ended` of its change, keyed `run_ended:<change>`. The item SHALL name the run's short id and the reason (the unit not active, the process gone, the key lapsed, or the silence), say that its work is kept under the run's ref, and name `mix lagrange.loop log <run>` as evidence.

#### Scenario: one item per ended run {#coding-loop/FR-2046/S1}
- **GIVEN** a live loop of a change whose unit `lagrange-loop-<id>` is not active
- **WHEN** the watch ticks twice
- **THEN** one open `run_ended` item exists for the orchestrator, keyed `run_ended:<change>`, naming `run <id>`, `lagrange-loop-<id> is not active` and that its work is kept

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
shell run on the seat's share. A gate check of a heavy run
(`testing/FR-935`) while the loop's environment sets
`GATEHOUSE_HOST_HEAVY_RUNS` (`testing/FR-1231`) SHALL instead start with
`GATEHOUSE_SEATS` set to that count and with the busy-wait flags and no
`+S` in `ERL_AFLAGS`, so the run and its test lanes share the host's cores
by the heavy runs. A value the loop's own environment already sets SHALL
be kept, and `GATEHOUSE_VM_SCHEDULERS=off` in that environment SHALL
leave `+S` out.

#### Scenario: a gate check and a turn carry the share {#coding-loop/FR-419/S1}
- **GIVEN** 16 online schedulers and a limit of 32 turns at once
- **WHEN** the loop runs a gate check through a stand-in `mix` and a turn through a stand-in agent CLI, each printing its environment
- **THEN** both print `GATEHOUSE_SEATS=32` and an `ERL_AFLAGS` holding `+S 2:2` and the busy-wait flags

#### Scenario: the off switch reaches the gate and the turn {#coding-loop/FR-419/S2}
- **GIVEN** `GATEHOUSE_VM_SCHEDULERS=off` in the loop's environment
- **WHEN** the loop runs the same gate check and turn
- **THEN** both print the busy-wait flags and no `+S`

#### Scenario: a heavy gate under a host bound takes the host's cores {#coding-loop/FR-419/S3}
- **GIVEN** 16 online schedulers, a limit of 12 turns at once and `GATEHOUSE_HOST_HEAVY_RUNS=1` in the loop's environment
- **WHEN** the loop runs a `prepush` and a `precommit` gate check through a stand-in `mix` printing its environment
- **THEN** the `prepush` prints `GATEHOUSE_SEATS=1` and an `ERL_AFLAGS` of the busy-wait flags with no `+S`, and the `precommit` prints `GATEHOUSE_SEATS=12` and `+S 2:2`

### Requirement: `coding-loop/FR-10314` - a fault drill acts only on its copy

A fault drill SHALL refuse, injecting nothing, unless the OS user is the copy profile's `user` and its own repo answers on the profile's `database`. Every fault, event and poll of the drill SHALL run on that repo, never the loop's default repo. An alert open when the fault goes in SHALL count as detected at the injection.

#### Scenario: a drill by the wrong user or on the wrong database is refused {#coding-loop/FR-10314/S1}
- **GIVEN** a copy profile naming user `loopdrill` and a database
- **WHEN** the drill runs as another OS user, or with a repo on another database
- **THEN** it is refused, nothing is injected, no drill event is recorded, and no Ash call of the drill runs without the drill's repo

#### Scenario: an alert already open is detected at the injection {#coding-loop/FR-10314/S2}
- **GIVEN** an alert under the fault's key, open before the fault
- **WHEN** the fault is injected and the alert closes
- **THEN** the drill reads detection at 0.0 minutes and the heal from the close

### Requirement: `coding-loop/FR-2164` - a thin deep task is briefed before its coder starts

A task is thin when `verification/FR-9146` would warn for it. When the loop picks a thin task tiered `deep`, in a change that is not `critical` and whose tasks name no path of `openspec/guards.txt`, it SHALL first run one `brief` turn on the planner entry with the scout of `coding-loop/FR-2160`, unless `loop: [brief: false]`. The brief turn SHALL run under the planner entry's `max_turns:` and `max_budget_usd:`.

The turn SHALL append to the task's text in `tasks.md` the files, functions and scenario ids the task concerns, and SHALL either change its tier to `standard` or keep `deep` and add `{briefed: REASON}`. Before keeping it, the runner SHALL check that the edit changed only `tasks.md`, only that task's line and indented lines, kept every word the task had, and set a tier of `standard` or `deep`; an edit that fails the check SHALL be discarded and recorded as `brief_rejected` with the reason. A kept edit SHALL stay in the worktree's `tasks.md`, uncommitted, and land with that task's own commit (the task commit of the lane), so the brief adds no commit and the pre-commit gate runs once; the coder turn SHALL launch on the tier read after the edit, and a retry, an escalation or the review SHALL read the briefed text from the worktree or, once committed, from the branch.

A task SHALL NOT be briefed when it carries `{briefed:}`, which an author may also write to keep a thin task `deep` unbriefed, or when it is not thin. A brief turn that fails, is refused, or is rejected SHALL leave the task unchanged and `deep`; a task SHALL be briefed at most twice, after which its coder runs on `deep` without a brief. A briefed `standard` task that later escalates SHALL escalate by `coding-loop/FR-2157` and keep its brief. The tokens of brief turns SHALL be counted in the figures of `coding-loop/FR-2159` under the tier `brief`, and briefed tasks SHALL be shown apart there.

#### Scenario: a thin task becomes standard {#coding-loop/FR-2164/S1}
- **GIVEN** a `coupled` change whose task 2.1 is `{tier: deep}` and says "hold the account per model" with no file and no scenario id, and a brief turn that names `packages/lagrange_loop/lib/lagrange/loop/limit_hold.ex` and `coding-loop/FR-2168/S1` and re-tiers it
- **WHEN** the loop picks task 2.1
- **THEN** a `brief` turn on the planner entry runs first, task 2.1's text in `tasks.md` still holds "hold the account per model", names that file and scenario and carries `{tier: standard}`, no commit was made between the brief and the coder turn, and the coder turn launches on the `standard` entry

#### Scenario: a critical change is not briefed {#coding-loop/FR-2164/S2}
- **GIVEN** the same thin `deep` task in a `critical` change
- **WHEN** the loop picks it
- **THEN** no `brief` turn runs and the coder turn launches on the `deep` entry

#### Scenario: a failed brief changes nothing {#coding-loop/FR-2164/S3}
- **GIVEN** a thin `deep` task whose first brief turn ended refused by a usage limit and whose second brief turn failed
- **WHEN** the loop picks it a third time
- **THEN** its text in `tasks.md` is unchanged, no `brief` turn runs, and the coder turn launches on the `deep` entry

#### Scenario: an edit beyond the task is discarded {#coding-loop/FR-2164/S4}
- **GIVEN** a thin `deep` task 2.1 whose brief turn appends to 2.1 and also rewrites the text of task 2.2
- **WHEN** the brief turn ends
- **THEN** `tasks.md` is as before the turn, a `brief_rejected` event names task 2.1, and the coder turn launches on the `deep` entry

### Requirement: `coding-loop/FR-2165` - a review of gate and mechanical tasks runs on the light reviewer

A review whose covered tasks all ran at tier `gate` or `mechanical`, counted by the last tier each task ran at with escalations included, SHALL launch on `loop: [models: [light_reviewer:]]`, default `[model: "sonnet", effort: "medium"]`. A review covering any task of another tier, or of no tier, and the review of any `critical` change SHALL launch on the entry `coding-loop/FR-2157` picks for its highest tier. The configuration SHALL refuse a `light_reviewer` on the same model as the `mechanical` entry, as it refuses a reviewer on the coder's model.

#### Scenario: a mechanical change on sonnet {#coding-loop/FR-2165/S1}
- **GIVEN** a `coupled` change whose tasks are one `mechanical` and one `gate`, and no `light_reviewer` setting
- **WHEN** its review launches
- **THEN** the launch record names `sonnet`/`medium`

#### Scenario: one standard task keeps the reviewer {#coding-loop/FR-2165/S2}
- **GIVEN** a `coupled` change with two `mechanical` tasks and one `standard` task
- **WHEN** its review launches
- **THEN** the launch record names the `standard_reviewer` entry of `coding-loop/FR-2157`, `opus`/`medium` by default

#### Scenario: an escalated mechanical task keeps the reviewer {#coding-loop/FR-2165/S3}
- **GIVEN** a `coupled` change whose two tasks are tiered `mechanical`, one of which escalated and closed on the `standard` entry
- **WHEN** its review launches
- **THEN** the launch record names the `standard_reviewer` entry, not `light_reviewer`

### Requirement: `coding-loop/FR-10242` - a landing builds the migration chain it changes

When `mix lagrange.ship` merges a branch that changes a project's migrations
(`priv/repo/*migrations/`), it SHALL build that project's whole migration
chain on a scratch database through the project's test helper before the
push. A branch whose chain does not build SHALL stay off `main`, as red, and
its finding SHALL name the migration file in the failure's output. The next
branch SHALL go on.

#### Scenario: a merged chain that does not build {#coding-loop/FR-10242/S1}
- **GIVEN** a branch whose migration fails to build on the merged chain, and two other branches, one with a migration that builds
- **WHEN** `mix lagrange.ship` runs on the three
- **THEN** the first is red, its finding names its migration file, the other two land, and the chain was built once for each branch that changed a migration

### Requirement: `coding-loop/FR-1581` - the opening reads the openspec tree once

`Gatehouse.OpenSpec.Roadmap.build/3` SHALL accept a `tree:` option holding an already loaded tree and SHALL then not load the tree itself. The loop's `Opening.build` SHALL load the tree once and pass it to every helper and to `Roadmap.build`.

#### Scenario: a passed tree is not loaded again {#coding-loop/FR-1581/S1}
- **GIVEN** a fixture root and a tree loaded from it, then the fixture's change directories removed
- **WHEN** `Roadmap.build(root, settings, tree: tree)` runs
- **THEN** its rows are those of the loaded tree and no change directory is read

#### Scenario: no option, same result {#coding-loop/FR-1581/S2}
- **GIVEN** a fixture root
- **WHEN** `Roadmap.build(root)` and `Roadmap.build(root, settings, tree: Tree.load(root, settings))` run
- **THEN** the two roadmaps are equal

#### Scenario: one opening loads the tree once {#coding-loop/FR-1581/S3}
- **GIVEN** a fixture root with 30 changes and a counter on `Tree.load`
- **WHEN** `Opening.build` runs
- **THEN** the counter reads 1

### Requirement: `coding-loop/FR-10300` - a repeated alert is one item that counts its repeats

The key of every alert the steward, the health pass or the watch opens SHALL name its class and its subject only, never a count, a duration, a time or a hash of its text. Opening a key that is open SHALL count the repeat on the open item, its `seen` raised by one and `last_seen_at` set to the time, and SHALL open no item. The health pass SHALL count its repeats in one update per pass, and SHALL close an alert whose check passes again (`coding-loop/FR-1617`).

#### Scenario: two passes with different timings keep one item {#coding-loop/FR-10300/S1}
- **GIVEN** a steward whose last five results failed
- **WHEN** the health pass runs at 03:10 and at 04:10, and again after a success
- **THEN** one `alert:steward:failing` item is open after the second pass, `seen` 2 with its `last_seen_at`, and none after the third

#### Scenario: a key raised again counts on the open item {#coding-loop/FR-10300/S2}
- **GIVEN** an open `land_ratio:repo` item
- **WHEN** the same key is opened again with another reason
- **THEN** the open item is returned with `seen` 2 and no second item opens

### Requirement: `coding-loop/FR-10301` - a flow-stopping item is critical

An item SHALL have a `severity`, computed in the store from its key: `critical` for the classes that stop the flow, `pin:` (the loop settings or the runtime unreadable or stale), `land_ratio:` (landing under its floor), `stall:` (an idle loop with work, and the flow floors of the steward: output, seat and finish-park), `alert:stuck:` (a unit with no progress line), `alert:idle:` (every seat idle while work waits) and `alert:delivery:lag:` (a deployed commit behind green); `normal` otherwise. `inbox --critical` SHALL list the critical items only; `inbox --wait N --critical` SHALL return on the first poll that finds a new critical item and SHALL NOT return on a normal one; `brief` SHALL print the open critical items first, in a part the byte cap never drops.

#### Scenario: the flow-stopping classes are critical {#coding-loop/FR-10301/S1}
- **GIVEN** open items keyed `pin:main`, `land_ratio:resher`, `stall:resher`, `alert:stuck:u:x`, `alert:idle:178`, `alert:disk:/srv` and a notice with no key
- **WHEN** the inbox entries are read
- **THEN** the first five are critical and the last two normal

#### Scenario: a critical wait returns on the critical item only {#coding-loop/FR-10301/S2}
- **GIVEN** an orchestrator waiting with `--critical`
- **WHEN** a normal alert opens and then `pin:main`
- **THEN** the wait returns `pin:main` alone

#### Scenario: the brief leads with the critical items {#coding-loop/FR-10301/S3}
- **GIVEN** an open notice and an open `land_ratio:resher` item
- **WHEN** the brief is built
- **THEN** its first part is `critical:` naming `land_ratio:resher`, before `loops:`

### Requirement: `coding-loop/FR-10302` - the person may delegate their items to the orchestrator

A repository of the estate MAY set `person_delegate: [to: :orchestrator, grant: N]`, N citing the person's standing grant. While it is set, the orchestrator's inbox (`inbox --for orchestrator`, its `--wait`) SHALL list the items addressed to the person too, and `answer` and `decide --by orchestrator` SHALL be accepted on them, each decision recorded with `decided_by` `orchestrator (delegated, grant N)`. Without the setting, an item addressed to the person SHALL stay refused to the orchestrator (`coding-loop/FR-054`).

#### Scenario: under the grant the orchestrator decides the person's item {#coding-loop/FR-10302/S1}
- **GIVEN** an estate whose repository sets `person_delegate: [to: :orchestrator, grant: 13]` and an item addressed to the person
- **WHEN** the orchestrator decides it
- **THEN** the orchestrator's inbox lists the person's items and the decision is recorded by `orchestrator (delegated, grant 13)`

#### Scenario: without the setting nothing changes {#coding-loop/FR-10302/S2}
- **GIVEN** an estate whose repository sets no `person_delegate`
- **WHEN** the orchestrator decides an item addressed to the person
- **THEN** it is refused as addressed to the person and the item stays undecided

### Requirement: `coding-loop/FR-10303` - a state item expires after 48 hours

Each health pass SHALL close, in one update, every open `wait`, `notice`, `run_ended` and `oom_killed` item opened more than 48 hours before, with `closed_as` `expired`. The first pass after this lands SHALL clean the backlog through the same rule. A wait that still holds SHALL be opened again by the next watch tick.

#### Scenario: an old wait, notice and run_ended item expire {#coding-loop/FR-10303/S1}
- **GIVEN** a `wait`, a `notice`, a `run_ended` and an `oom_killed` item opened 49 hours ago, a `wait` opened now and an alert opened 49 hours ago
- **WHEN** the expiry runs
- **THEN** the four old items close as `expired`, the new wait and the alert stay open, and a second run expires nothing

### Requirement: `coding-loop/FR-10304` - the MCP server answers from the loop's host

When the product's hosts file (`coding-loop/FR-404`) names a host whose SSH target is not this machine, the `lagrange-loop` MCP server SHALL run each tool's command on that host, the default entry else the first, as `cd DIR && mix lagrange.loop COMMAND ARGS` over SSH. When the host cannot be reached, the tool SHALL fail saying so and that this machine's store is local and stale, and SHALL NOT answer from it.

#### Scenario: a tool runs on the host entry {#coding-loop/FR-10304/S1}
- **GIVEN** a host entry `gate=gate@far.example:/srv/loop`
- **WHEN** the tool `inbox` is called with `--for orchestrator --critical`
- **THEN** the command runs over SSH on `gate@far.example` in `/srv/loop` and its output is the tool's answer

#### Scenario: an unreachable host is said, not hidden {#coding-loop/FR-10304/S2}
- **GIVEN** the same host entry and SSH exiting 255
- **WHEN** a tool is called
- **THEN** the answer is an error naming the host as not reachable and the local store as stale

### Requirement: `coding-loop/FR-2178` - a review holds the diff against the design and refuses a nil tenant

The loop reviewer's prompt SHALL name the change's `design.md` among what was approved. Beside the subjects of `coding-loop/FR-1630`, the prompt SHALL list as subjects each design decision (`D` and a number) that a task covered by the diff cites, and each struct field, attribute or argument the diff adds or changes whose name is in `openspec: [tenant_fields:]` (default `["tenant_id"]`). The verdict SHALL answer a decision `met` with a file and line, `scr` naming an SCR of the change whose status is `accepted`, or `departed`, and a tenant field `met` with a test that refuses `nil` for it, or `missing`. The runner SHALL record one blocking finding for each `departed` or `missing` answer, each listed subject without an answer, and each `scr` answer naming an SCR that is not `accepted`, and SHALL handle a `pass` verdict with such a finding as `block`. The `lagrange-reviewer` skill SHALL ask the same two items in a lane review, each a blocking finding when missing.

#### Scenario: a departure from a cited decision blocks a pass {#coding-loop/FR-2178/S1}
- **GIVEN** a change whose task 1.1 cites D1, a diff covered by 1.1, and a `pass` verdict that answers D1 `departed`
- **WHEN** the runner handles the verdict
- **THEN** the prompt named `design.md` and listed D1, and the runner records a blocking finding naming D1 and sends the change to a repair run

#### Scenario: a tenant field without a nil test blocks {#coding-loop/FR-2178/S2}
- **GIVEN** a diff that adds a `tenant_id` field to a struct, and a `pass` verdict with no answer for it
- **WHEN** the runner handles the verdict
- **THEN** the runner records a blocking finding naming the field as unanswered

#### Scenario: answered subjects pass {#coding-loop/FR-2178/S3}
- **GIVEN** the diffs of S1 and S2 and a verdict answering D1 `scr` naming an accepted SCR and the field `met` with a test file and line
- **WHEN** the runner handles a `pass` verdict
- **THEN** it archives the change, and the `reviewed` event holds both answers

### Requirement: `coding-loop/FR-2037` - one read-only command answers an orchestrator check-in

`mix lagrange.loop checkin [--since TIME] [--json]` SHALL print the host's one-minute load per CPU; each loop that ended after the stored cursor (or `--since`), with its change and exit code, read from the loop store; each held slot and heavy seat with its holder pid and whether that pid is alive; for each loop repository whose mirror holds `green`, the `main` and `green` shas, green's committer age and the number of commits `main` is ahead; and each live run with no event in the last 30 minutes with the time of its last event. It SHALL then store the time of this check-in as the cursor in the person's state directory. It SHALL start, stop, free and move nothing. `--json` SHALL carry the same sections as keys.

#### Scenario: only what is new since the last check-in {#coding-loop/FR-2037/S1}
- **GIVEN** fixture loops that ended with exit 75 before the stored cursor and with exit 10 after it
- **WHEN** `checkin --json` runs
- **THEN** the ended section holds only the exit 10 loop, and a second `checkin --json` holds none

#### Scenario: a dead holder is named {#coding-loop/FR-2037/S2}
- **GIVEN** a held fixture slot whose recorded pid is not alive and a held seat whose pid is alive
- **WHEN** `checkin --json` runs
- **THEN** the holders section names both pids, the slot's as dead and the seat's as alive, and both locks are still present afterwards

#### Scenario: green and stalled runs {#coding-loop/FR-2037/S3}
- **GIVEN** a bare fixture mirror whose green is 40 commits behind main, and a live fixture run whose last event is 45 minutes old
- **WHEN** `checkin --json` runs
- **THEN** it reports green 40 commits behind with its age, and the stalled section names that run with the time of its last event

### Requirement: `coding-loop/FR-376` - the spend cap counts each call once

The session spend of `coding-loop/FR-285` SHALL count each model call
once, however many stream events that call emits, so the calls that
halt a turn are the calls its turn event reports. A call SHALL be
identified by its message id together with its input, cache-creation
and cache-read tokens: the events of one call share all four, and a
later call that reuses the message id, as the agent CLI does within a
turn, carries other figures and SHALL count as a call of its own. The
turn's figures, its peak and the spend counter SHALL read calls by this
one identity. A turn halted by the cap SHALL record its overflow with
the kind `total`, and its ask SHALL name the sum and the cap.

#### Scenario: a call of several events counts once {#coding-loop/FR-376/S1}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, `repairs: 0`, and a fake agent whose calls each have 90000 input tokens and emit three assistant events with one message id
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, not its first, and the run parks blocked with an ask naming 270000 and 200000 and an overflow event of kind `total`

#### Scenario: under the cap {#coding-loop/FR-376/S2}
- **GIVEN** the settings of S1 and a fake agent with two calls of 90000 input tokens, each emitting three events, and a closing note
- **WHEN** a coder turn runs
- **THEN** the turn is not halted and the task closes

#### Scenario: a reused message id is two calls {#coding-loop/FR-376/S3}
- **GIVEN** a stream fixture of the probe sequence: two assistant events of message id `msg_011Ch2u8` with input 2, cache creation 12545 and cache read 11382, two user tool results, then an assistant event of the same id with input 2, cache creation 234 and cache read 23927
- **WHEN** the stream's calls and figures are read
- **THEN** there are two calls with contexts 23929 and 24163, the figures sum cache creation 12779 and cache read 35309, the peak is 24163, and the events give two call keys

#### Scenario: reused ids count against the cap {#coding-loop/FR-376/S4}
- **GIVEN** the settings of S1 and a fake agent whose calls all carry one message id, with 80000, 85000, 90000 and 95000 input tokens, each emitting two events
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's input is 255000, and its overflow event has kind `total` and outcome `blocked`

#### Scenario: a halted turn peaks at the context that halted it {#coding-loop/FR-376/S5}
- **GIVEN** `session_tokens: 220000`, `repairs: 0`, and a fake agent whose calls all carry one message id, with contexts 100000, 150000, 230000 and 240000
- **WHEN** a coder turn runs
- **THEN** the turn halts at its third call, its turn event's peak is 230000 and its input 480000, and its overflow event has kind `hard`

#### Scenario: output grows within a call {#coding-loop/FR-376/S6}
- **GIVEN** default weights and a fake agent whose one call has three events of one message id, each with input 1000, cache creation 2000 and cache read 100000, and output 10, 40 and 120, and a closing note
- **WHEN** a coder turn runs
- **THEN** the call counts once with output 120, not 170 and not 10, and the turn event holds output 120 and `weighted` 14100

### Requirement: `coding-loop/FR-377` - a note-less halt at a wall continues while its session moves the tree

When a coder turn halts at its context budget or at its session spend
(`coding-loop/FR-285`) without a closing note, the run SHALL continue
the task in a fresh session from the kept tree with the handoff,
recording the overflow outcome `continue`, while the task has continued
fewer than `repairs` times in the run and the kept tree differs from
the tree the halted session started from: the task's tree when it
started, or the kept tree the last continue restored. A commit and a
changed diff both count. Halts at either wall share the one count. The
kept tree's blocking findings SHALL NOT decide it. When the session
moved no line or the continues are used up, a halt at the context
budget SHALL park with the outcome `choose` and its ask, and a halt at
the session spend SHALL park `blocked` with the ask of
`coding-loop/FR-285`. A prompt that starts over the budget SHALL park
blocked as before.

#### Scenario: the first halt continues {#coding-loop/FR-377/S1}
- **GIVEN** a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `continue`, the second turn starts in a new session with the first turn's edit in its tree, and 1.1 closes

#### Scenario: the second halt asks {#coding-loop/FR-377/S2}
- **GIVEN** `repairs: 1`, a `change_spend` that does not hold the change, and a fake agent whose turns on task 1.1 each edit a file and halt at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue`, the second is `choose`, the run parks waiting with the choose ask, and no third turn runs; with `repairs: 2` two continue, the third is `choose`, and no fourth turn runs

#### Scenario: a session that moved no line asks {#coding-loop/FR-377/S3}
- **GIVEN** a fake agent whose first turn on task 1.1 halts at the context budget with no note and writes no file
- **WHEN** the loop runs 1.1
- **THEN** the overflow event's outcome is `choose`, its reason says the session moved no line, and no second turn runs

#### Scenario: blocking findings do not stop the continue {#coding-loop/FR-377/S4}
- **GIVEN** `repairs: 1`, a check that reports three blocking findings, and a fake agent whose first turn on task 1.1 edits a file and halts at the context budget with no note
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event's outcome is `continue` and a second turn starts in a new session

#### Scenario: a spend halt that moved the tree continues {#coding-loop/FR-377/S5}
- **GIVEN** `session_tokens: 100000`, `session_spend: 2`, `repairs: 1`, and a fake agent whose first turn on task 1.1 edits a file and halts at the session spend with no note, and whose second turn closes 1.1 with a passing check
- **WHEN** the loop runs 1.1
- **THEN** the first overflow event has kind `total` and outcome `continue`, the second turn starts in a new session whose spend starts at 0, and 1.1 closes

#### Scenario: a spend halt that moved no line parks blocked {#coding-loop/FR-377/S6}
- **GIVEN** the settings of S5 and a fake agent whose first turn on task 1.1 halts at the session spend with no note and writes no file
- **WHEN** the loop runs 1.1
- **THEN** the overflow event has kind `total` and outcome `blocked`, the run parks blocked with an ask naming the sum and 200000, and no second turn runs

### Requirement: `coding-loop/FR-2179` - a turn kind is one declaration

`Lagrange.Loop.Turn` SHALL be a behaviour whose module, one per turn kind, declares:
- `entry/2`: the model entry the turn launches on, as a role of `coding-loop/FR-022`, a tier of `coding-loop/FR-2157`, or `:runner` for a turn that starts no agent CLI;
- `tools/1`: the tools the session may call;
- `prompt/2`: the prompt text, from the task and the turn's context;
- `schema/0`: the JSON schema of the turn's answer;
- `check/2`: the findings the runner derives from the answer;
- `next/2`: the step that follows each outcome, one of `:tick`, `{:turn, KIND}`, `{:park, REASON}`, `:escalate` or `:hand_back`.

`Lagrange.Loop.Turn.Registry` SHALL list every kind, and a product SHALL be able to add kinds under `loop: [turn_kinds:]`. The runner SHALL launch each turn through one function that reads the kind's declaration. That function SHALL keep today's session spend, idle-round and soft walls, the account slot and the launch window of `coding-loop/FR-1876`, whatever the kind. When the loop starts, it SHALL refuse a `turn_kinds:` module that does not implement the behaviour, and a `next/2` that names a kind the registry lacks, naming the module and the kind. Each `turn` event SHALL carry the kind's name as `kind`.

#### Scenario: a new kind needs no runner edit {#coding-loop/FR-2179/S1}
- **GIVEN** a test module `Probe` that implements `Lagrange.Loop.Turn` with `entry: :mechanical`, read-only tools and a schema with one field, and is listed under `loop: [turn_kinds:]`
- **WHEN** a task's `next/2` returns `{:turn, :probe}`
- **THEN** a session launches on the `mechanical` entry with `Probe`'s tools, prompt and schema, the `turn` event names kind `probe`, and no line of `runner.ex` names `probe`

#### Scenario: a kind naming an unknown next kind is refused at start {#coding-loop/FR-2179/S2}
- **GIVEN** a kind whose `next/2` returns `{:turn, :tirage}` and no kind `tirage` in the registry
- **WHEN** the loop starts
- **THEN** it exits before picking a task, naming the module and `tirage`

#### Scenario: the walls hold for every kind {#coding-loop/FR-2179/S3}
- **GIVEN** the `rewrite` kind and a session whose context reaches `session_tokens`
- **WHEN** the call is counted
- **THEN** the turn halts with `halt: :budget`, as a coder turn does

### Requirement: `coding-loop/FR-2180` - the runner names no turn kind

The kinds `first`, `next`, `continue`, `repair`, `restart`, `escalate`, `blocked`, `answer`, `rewrite`, `merge`, `conflict`, `plan_split` and `review` SHALL each be a module of `coding-loop/FR-2179`, and so SHALL the `gate` turn of `coding-loop/FR-2158` once it exists. Each SHALL send the prompt, model entry, tools and schema it sends today and record the events it records today, with the same names and fields. No function in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` or the modules under `packages/lagrange_loop/lib/lagrange/loop/runner/` SHALL match, compare or branch on a kind name, and no `if` on `a.role` SHALL choose a model. A test SHALL fail, naming the file and line, when one does.

#### Scenario: a migrated kind sends the same request {#coding-loop/FR-2180/S1}
- **GIVEN** each of the thirteen kinds and the recorded request each sent before this change, for one fixture task
- **WHEN** the kind's turn launches through the declaration
- **THEN** its prompt, model entry, tools and schema equal the recorded ones

#### Scenario: a branch on a kind name fails the structural test {#coding-loop/FR-2180/S2}
- **GIVEN** a line `if kind == :review` added to `runner.ex`
- **WHEN** the structural test runs
- **THEN** it fails naming `runner.ex`, the line and `review`

#### Scenario: event names stay {#coding-loop/FR-2180/S3}
- **GIVEN** a task that is repaired once and then restarted
- **WHEN** the turns run through their declarations
- **THEN** the event log holds `repair` and `restart` events with the fields they had before this change

### Requirement: `coding-loop/FR-2181` - escalation climbs a declared ladder

`loop: [ladder:]` SHALL map a tier to `{AFTER, NEXT}`, where AFTER is a number of failed checks and NEXT a tier or `:restart`. The defaults SHALL be `mechanical: {2, :standard}`, `standard: {2, :deep}` and `deep: {:repairs, :restart}`, where `:repairs` reads the `repairs:` setting. An untiered task SHALL climb the `deep` rung. The failed checks SHALL be counted per task and per tier from the event log, so a restart of the loop keeps the count. When a task's count on its current tier reaches AFTER, the next turn SHALL be the `escalate` kind on NEXT's entry in a fresh session, or the `restart` kind of `coding-loop/FR-004` on the fallback entry. The runner SHALL not compare model names to decide an escalation. A tier of the ladder with no entry in `loop: [tiers:]`, and a ladder with a cycle, SHALL be refused at config load, naming the tier.

#### Scenario: a standard task climbs to deep after two failures {#coding-loop/FR-2181/S1}
- **GIVEN** a `{tier: standard}` task whose check failed twice on `standard`, with a loop restart between the two failures
- **WHEN** the runner picks the next turn
- **THEN** an `escalate` turn launches on the `deep` entry in a fresh session

#### Scenario: two tiers on one model still climb {#coding-loop/FR-2181/S2}
- **GIVEN** `loop: [tiers: [standard: [model: "sonnet"], deep: [model: "sonnet", effort: "high"]]]` and a `standard` task that failed twice
- **WHEN** the runner picks the next turn
- **THEN** it launches on the `deep` entry at effort `high`

#### Scenario: a cyclic ladder is refused {#coding-loop/FR-2181/S3}
- **GIVEN** `loop: [ladder: [standard: {2, :deep}, deep: {2, :standard}]]`
- **WHEN** the configuration loads
- **THEN** it raises, naming `deep` and `standard`

### Requirement: `coding-loop/FR-10234` - a loop parked only on holds frees its change

When every open run of a change's newest code loop waits on a hold that lifts
by itself, with no ask (`coding-loop/FR-779`), and the change has more open
tasks than those runs, the watch SHALL end that loop, give back its keys and
start the change again by the start rule in a free place. A loop of the change
SHALL skip only the tasks such a run holds and run the others; a newer loop
SHALL not supersede such a run (`coding-loop/FR-1946`), which keeps its hold
until it lifts. Once a newer loop of the change has ended, the change SHALL
wait on the hold. A run that waits on an ask SHALL keep holding its change
(`coding-loop/FR-363`).

#### Scenario: the change's other task starts {#coding-loop/FR-10234/S1}
- **GIVEN** change `c` with tasks 1.1 and 2.1 and a parked loop whose one run holds task 1.1 on `change:x`
- **WHEN** the watch ticks
- **THEN** it starts `c`, the parked loop ends converged and the held run still waits

#### Scenario: a lifted hold starts its task {#coding-loop/FR-10234/S2}
- **GIVEN** the change of S1 after its new loop ended converged
- **WHEN** the watch ticks on a moved base, then the hold lifts and the base moves again
- **THEN** `c` first waits on the hold, then starts

#### Scenario: a held task holds only itself {#coding-loop/FR-10234/S3}
- **GIVEN** change `x` with tasks 2.1 and 2.2 and a run held on a wait with no ask on task 2.1
- **WHEN** a loop of `x` starts
- **THEN** it runs task 2.2, records 2.1 held on that run, and the run still waits

### Requirement: `coding-loop/FR-10294` - a stop names its unready prerequisite in `waits_on` and holds on it

The closing note's schema SHALL offer a `waits_on` field: an earlier task of the change (`6.1`), a task of another change (`CHANGE#6.1`) or another change's name. A note with no `blocked` object that sets `waits_on` SHALL be read as the wait `waits_on_task` (a task id) or `waits_on_change` (a change) and held as `coding-loop/FR-779` holds that wait: no ask, the hold `after:ID`, `after:CHANGE ID` or `change:NAME`, lifted only once the task is committed on the base or the change landed. A `blocked` object SHALL win over `waits_on`.

#### Scenario: a stop waiting on an earlier task starts no run until the task is on the base {#coding-loop/FR-10294/S1}
- **GIVEN** task 2.1 of change `c` whose turn ends with `waits_on: "1.1"` and no commit of task 1.1 on the base
- **WHEN** the loop runs `c` again on the same base, then after task 1.1 is committed on the base
- **THEN** the run is held on `after:1.1` with no ask, the second run sends no turn, and the third converges task 2.1

#### Scenario: waits_on reads its three forms {#coding-loop/FR-10294/S2}
- **GIVEN** notes with `waits_on` `6.1`, `151#1.5`, `enter-opening-balances` and a blank one
- **WHEN** the runner reads them
- **THEN** they hold on `after:6.1`, `after:151 1.5` and `change:enter-opening-balances`, the blank one is no wait, and a `blocked` object set beside `waits_on` is read instead

### Requirement: `coding-loop/FR-10295` - a second stop with no edit on unchanged base content holds the run

When a turn stops with no edit and no wait, and the task's previous stop also made no edit on the same base content (the content of the files the task names at the base, or the base's whole tree when it names none), the runner SHALL hold the run on `base:DIGEST PATH...` with no ask instead of parking it on an ask, and the hold SHALL lift only once that content at the base differs.

#### Scenario: two stops with no edit hold until a named file changes {#coding-loop/FR-10295/S1}
- **GIVEN** task 1.1 naming `lib/a.ex`, whose turn stops with no edit, and whose resumed turn stops again with no edit on the same base
- **WHEN** the loop runs again on the same base, the base then changes `lib/other.ex`, then `lib/a.ex`
- **THEN** the second stop holds the run on `base:… lib/a.ex` with no ask, the run sends no turn, the hold stays after the change to `lib/other.ex` and lifts after the change to `lib/a.ex`

### Requirement: `coding-loop/FR-10296` - status counts the held runs per prerequisite

`status` SHALL print the runs held on a wait under one line per prerequisite, naming it (`task CHANGE#ID ticked on the base`, `change NAME landed`, `the base changes PATH...`), the count of runs it holds and those runs.

#### Scenario: two runs waiting on one change are one line {#coding-loop/FR-10296/S1}
- **GIVEN** task 1.1 of `c` and task 1.1 of `d`, each stopped with `waits_on: "x"`
- **WHEN** `status` prints
- **THEN** it prints one line `change x landed: 2 held (…)` naming both runs

### Requirement: `coding-loop/FR-10297` - the no-edit share is measured per hour and alerted past a quarter

Each clock `vitals` entry SHALL record `no_edit_turns`: the coder turns (reviewer turns aside) of the hour before it and those that made no edit, counted in the database; `mix lagrange.loop metrics --no-edit [--days N] [--json]` SHALL print them per window. At each clock window the vitals pass SHALL keep one item `no_edit_turns` addressed to the orchestrator open while more than 25% of the coder turns of the last 2 h made no edit, and close it otherwise.

#### Scenario: a no-edit share over a quarter opens one item, which closes when it falls {#coding-loop/FR-10297/S1}
- **GIVEN** 1 of 4 coder turns without an edit in the last 2 h, then 2 of 5 with three reviewer turns beside them, then 1 of 7
- **WHEN** the vitals pass runs at each of three hourly windows
- **THEN** no item opens at the first, one orchestrator item names "2 of 5" at the second, it is closed at the third, and the three entries hold 4/1, 1/1 and 6/0 turns and no-edit turns

### Requirement: `coding-loop/FR-2168` - a per-model weekly limit holds only that model's turns

A turn ended by a rejected `rate_limit_event` whose `rateLimitType` is `seven_day_<family>`, where `<family>` is a substring of the model of a configured entry, SHALL place the hold `limit:<account>@<family>` until the reported reset, or for the default span of `coding-loop/FR-013` when the event reports none. The family SHALL come from the event's type, not from the model of the turn it ended. That hold SHALL stop only turns whose entry's model contains `<family>`; turns on other models of the account SHALL start as before, and a turn already running SHALL not be stopped. A rejection of type `five_hour`, `seven_day` or a `seven_day_<family>` matching no configured model, and a refusal read from result text alone, SHALL hold `limit:<account>` as `coding-loop/FR-013` does.

When a picked task's entry, the escalation entry it would run on included, is held, the runner SHALL record that task and every later open task of the same change as skipped with the reason `held by limit:<account>@<family> until <time>`, as it records a `{hold:}` marker (`coding-loop/FR-430`), and SHALL go on with the picked tasks of the run's other changes. It SHALL never start a later task of a change ahead of an earlier one that is held. A change whose review entry is held SHALL wait for review the same way. When every picked task is held, the run SHALL wait as it does for an account hold. The `limit_hold` event and the orchestrator notice SHALL name the family, and the notice key SHALL be `limit:<account>@<family>:<until>`.

Each reader of `limit:` holds SHALL count `limit:<account>@<family>` as a hold of that account for that family and SHALL never read `<account>@<family>` as an account name. `LimitHold.until/1` SHALL keep returning the account-wide hold only, so `Lagrange.Loop.Accounts.take` and the session readers still hand out an account held only for a family. `LimitHold.until/2`, given an account and an entry's model, SHALL return the later of the account-wide hold and the hold of that model's family, and the runner SHALL check it before each turn. Holds of one target SHALL accumulate as they do today and every reader SHALL take the latest. `LimitHold.observe/2` SHALL keep the last reading of each window the events report, the per-model windows included, and `LimitHold.uses/0` SHALL return, per account, each window's last reading; its readers (the launch window, the state reporter, `mix lagrange.loop`) SHALL read the account-wide windows from it as before. Config load SHALL refuse an account directory whose path contains `@`.

#### Scenario: an opus weekly refusal leaves another change's sonnet task running {#coding-loop/FR-2168/S1}
- **GIVEN** a run over changes `a` and `b` on one account, where `a` has open tasks 1.1 `deep` (opus) and 1.2 `standard` (sonnet) and `b` has open task 1.1 `standard` (sonnet), and a turn of `a` 1.1 ended by a rejected `rate_limit_event` of type `seven_day_opus` resetting in two days
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>@opus` exists, no `limit:<account>` hold exists, tasks `a` 1.1 and `a` 1.2 are recorded skipped with the reason naming `limit:<account>@opus`, and a turn of `b` 1.1 starts on sonnet

#### Scenario: the account-wide window still holds every model {#coding-loop/FR-2168/S2}
- **GIVEN** the same run and a turn ended by a rejected `rate_limit_event` of type `seven_day`
- **WHEN** the runner picks its next turn
- **THEN** the hold `limit:<account>` exists and no turn starts on that account until it lifts

#### Scenario: a family no entry uses holds the account {#coding-loop/FR-2168/S3}
- **GIVEN** entries on opus, sonnet and haiku only, and a turn ended by a rejected `rate_limit_event` of type `seven_day_fable`
- **WHEN** the runner places the hold
- **THEN** the hold is `limit:<account>`, not `limit:<account>@fable`

#### Scenario: the token report reads the family hold {#coding-loop/FR-2168/S4}
- **GIVEN** a hold `limit:<account>@opus` placed for 120 minutes
- **WHEN** `mix lagrange.loop metrics --tokens` runs
- **THEN** it reports 120 held minutes for that account under the family `opus`, none under the account-wide line, and no account row named `<account>@opus`

#### Scenario: an account held only for opus still takes a sonnet turn {#coding-loop/FR-2168/S5}
- **GIVEN** one account with a hold `limit:<account>@opus` until tomorrow and no account-wide hold
- **WHEN** `Accounts.take` runs for a `standard` turn on sonnet, and `LimitHold.until/2` is asked for that account with `opus` and with `sonnet`
- **THEN** the account is taken, `until/2` returns tomorrow for `opus` and nothing for `sonnet`, and `until/1` returns nothing

### Requirement: `coding-loop/FR-2104` - a change starts on the tasks its unmet dependencies do not hold

The watch SHALL start an approved, planned change that has an unmet dependency when at least one of its open tasks is free of every unmet dependency (`verification/FR-9123`), and SHALL keep it waiting on its dependencies when none is. The loop's task picker SHALL skip each task an unmet dependency outside the loop's own changes holds, with the reason `held by its dependency D, which R`, and SHALL run the free tasks in their usual order.

#### Scenario: the watch starts a change with a free task and its loop skips the held one {#coding-loop/FR-2104/S1}
- **GIVEN** approved change b with an open task on `lib/b/ledger.ex`, and c depending on b with task 1.1 on `lib/c/form.ex` and task 1.2 on `lib/b/ledger.ex`
- **WHEN** the watch ticks and c's tasks are picked
- **THEN** b and c start, 1.1 is picked and 1.2 is skipped as held by its dependency b, which has not landed

#### Scenario: a dependency in the loop's own line holds no task {#coding-loop/FR-2104/S2}
- **GIVEN** the changes of S1 run in one loop
- **WHEN** c's tasks are picked
- **THEN** 1.1 and 1.2 are both picked

#### Scenario: a change whose every task is held waits {#coding-loop/FR-2104/S3}
- **GIVEN** b of S1, and c depending on b whose only task names no path
- **WHEN** the watch ticks
- **THEN** b starts and c waits on b

### Requirement: `coding-loop/FR-10330` - the loop runtime's build env stays out of slot commands

A command the runner spawns in a slot or worktree SHALL run with `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE` and `LAGRANGE_PATH` unset unless the caller names one in its `env`, so the slot builds in its own `_build`.

#### Scenario: the runtime build root does not reach a slot command {#coding-loop/FR-10330/S1}
- **GIVEN** the runner process has `MIX_BUILD_ROOT` set
- **WHEN** a slot command runs through `Lagrange.Loop.Spawn.cmd/3`
- **THEN** the command sees no `MIX_BUILD_ROOT`, and a variable the caller names keeps its value

#### Scenario: a new slot command cannot skip the helper {#coding-loop/FR-10330/S2}
- **GIVEN** the sources of `lagrange_loop`
- **WHEN** a `System.cmd` outside `Spawn` does not go through `Spawn`
- **THEN** the scan fails naming its file and line

### Requirement: `coding-loop/FR-10390` - every child of the loop starts through one spawn helper

Every child process `lagrange_loop` starts SHALL start through `Lagrange.Loop.Spawn`: its env is the caller's with `MIX_BUILD_ROOT`, `MIX_BUILD_PATH`, `MIX_DEPS_PATH`, `MIX_LOCKFILE`, `LAGRANGE_PATH`, `GIT_DIR`, `GIT_WORK_TREE`, `GIT_INDEX_FILE` and the other git location variables unset unless the caller names or inherits one; it runs in its own process group under a required deadline, and that group is killed when the deadline passes (status 124), when the caller exits or when its port closes; its kept output is capped. The commit guards and gates of agent work run as `GATEHOUSE_ACTOR=agent`, never the inherited runner actor.

#### Scenario: a poisoned parent env does not reach a child {#coding-loop/FR-10390/S1}
- **GIVEN** the loop process has the runtime and git variables set to sentinels
- **WHEN** a child starts through `Spawn.cmd/3` naming `MIX_DEPS_PATH` and inheriting `LAGRANGE_PATH`
- **THEN** the child sees the named and inherited values and none of the other sentinels

#### Scenario: the deadline kills the whole process group {#coding-loop/FR-10390/S2}
- **GIVEN** a child that starts a grandchild and sleeps
- **WHEN** its deadline passes
- **THEN** the call returns status 124 and the grandchild is gone within seconds

#### Scenario: the caller's exit kills the whole process group {#coding-loop/FR-10390/S3}
- **GIVEN** a child with a grandchild started by an Erlang process
- **WHEN** that process is killed
- **THEN** the grandchild is gone within seconds

#### Scenario: a new spawn outside the helper fails the scan {#coding-loop/FR-10390/S4}
- **GIVEN** the sources of `lagrange_loop/lib`
- **WHEN** a `System.cmd`, `System.shell`, `Port.open`, `:os.cmd` or `:erlang.open_port` appears outside `Spawn` and the exempt file
- **THEN** the scan fails naming its file and line

#### Scenario: the loop's entry points start clean children {#coding-loop/FR-10390/S5}
- **GIVEN** a poisoned parent env with `GATEHOUSE_ACTOR=runner` and a `mix`, `git` and agent CLI on `PATH` that record their env
- **WHEN** `TaskGate.guards/2`, `Gate.check/4`, `MainStatic.check/2`, `Worktree.prepare/2` and `Cli.turn/2` run with no command stub
- **THEN** no sentinel reaches any child, and the guard, gate and agent children run as `GATEHOUSE_ACTOR=agent`

#### Scenario: a read-only edit blocks under a runner actor {#coding-loop/FR-10390/S6}
- **GIVEN** a real git repo whose approved spec a coder edited, and a loop process with `GATEHOUSE_ACTOR=runner`
- **WHEN** the commit guards run
- **THEN** `readonly` blocks and the check is gaming

### Requirement: `coding-loop/FR-2690` - a gettext catalog merges by entry

The `po` merge driver SHALL merge a gettext catalog by entry, keyed by `msgctxt` and `msgid`: an entry only one
side added, changed or removed SHALL take that side, an entry both sides changed alike SHALL be kept once, and an
entry both sides changed differently SHALL stay marked with conflict markers, failing the merge. The output SHALL
be sorted by `msgid`, the header first. A side that does not parse as a catalog SHALL take git's text merge.
`Gatehouse.MergeDrivers.config/1` SHALL register the driver and `mix gatehouse.install` SHALL write the
`.gitattributes` line `priv/gettext/**/*.po merge=po`.

#### Scenario: entries each side touched alone {#coding-loop/FR-2690/S1}
- **GIVEN** a catalog where one branch translates `Open` and adds `Close`, and the other translates `Save` and adds `Add`
- **WHEN** they merge
- **THEN** no conflict remains and the catalog holds the four entries, translated, in the order `Add`, `Close`, `Open`, `Save`

#### Scenario: one msgid translated two ways {#coding-loop/FR-2690/S2}
- **GIVEN** two branches that translate `Save` differently, and one that also translates `Open`
- **WHEN** they merge
- **THEN** the merge fails, `Save` stands between conflict markers with both translations, and `Open` is merged

#### Scenario: the same change on both sides {#coding-loop/FR-2690/S3}
- **GIVEN** two branches that translate `Save` alike, and one that adds `Save` under `msgctxt "menu"`
- **WHEN** they merge
- **THEN** `Save` is kept once and the `menu` entry is a separate entry after it

### Requirement: `coding-loop/FR-2691` - a product names the writer of its generated files

`merge_writers:` in `.gatehouse.exs` SHALL list `{glob, mix task arguments}` pairs. When the landing regenerates the
files declared `merge=regenerate` that changed in a merge, a file with no built-in writer SHALL be written by the
task of the first glob that matches its path, each task run once in the merged tree; their output SHALL be
committed in the merge. A file no glob matches, or a task that exits non-zero, SHALL fail the regeneration naming
it.

#### Scenario: a generated file both sides changed {#coding-loop/FR-2691/S1}
- **GIVEN** `merge_writers: [{"gen.txt", TASK}]` where TASK writes `gen.txt` from the `src/*.txt` files, and two branches that each add a source and rewrite `gen.txt`
- **WHEN** they merge and the landing regenerates
- **THEN** `gen.txt` is TASK's output on the merged tree, the merge commit holds it and the tree is clean

#### Scenario: a writer that fails {#coding-loop/FR-2691/S2}
- **GIVEN** a `merge_writers:` task that exits 3
- **WHEN** the landing regenerates its file
- **THEN** it fails naming the task and its exit status

### Requirement: `coding-loop/FR-2692` - every checkout the loop and the lane gate make merges with the drivers

Each worktree or slot that `Lagrange.Loop.Worktree` places SHALL have the merge drivers of
`Gatehouse.MergeDrivers.config/1` registered in its repository, writing only the keys that differ. The loop host
role SHALL register them in every lane-gate seat clone: the first clone by `mix gatehouse.merge_driver`, each
other seat by a copy of the first clone's `merge.*` keys; a held first seat is left to its run.

#### Scenario: a fresh run worktree {#coding-loop/FR-2692/S1}
- **WHEN** the loop places a fresh worktree with `prepare: false`
- **THEN** `git config merge.tasks.driver` in it names `priv/tasks_merge.exs %O %A %B %P %L` and `merge.po.driver` names `priv/po_merge.exs`

#### Scenario: the lane-gate seat clones {#coding-loop/FR-2692/S2}
- **GIVEN** three seat clones whose first has a work tree
- **WHEN** the role's registration runs, and runs again
- **THEN** each clone holds the first clone's `merge.tasks.driver` and `merge.po.driver`, and the second run changes nothing

### Requirement: `coding-loop/FR-938` - a closed task's outcome record carries its estimate and size

The `loop_outcome` record the loop writes for a closed task SHALL carry,
besides its token and wall figures, the task's declared `estimate` (its
`{tokens: N}`, or none), its measured `size` (the context the task added
to its session), and its change's `stream` and `level`.

#### Scenario: the outcome names estimate and size {#coding-loop/FR-938/S1}
- **GIVEN** a loop task with `{tokens: 30000}` in change `a` of stream `gates` and level `process`, closing after its session's context grew by 41 000 tokens
- **WHEN** the runner records the task closed
- **THEN** the `loop_outcome` record carries estimate 30000, size 41000, stream `gates` and level `process`

#### Scenario: a task with no estimate {#coding-loop/FR-938/S2}
- **GIVEN** a loop task with no `{tokens: N}` marker
- **WHEN** it closes
- **THEN** the `loop_outcome` record carries no estimate and still carries its size

### Requirement: `coding-loop/FR-2187` - the coder prompt names the product's rules

A product MAY list rules under `loop: [coder_rules: [{name, fix}]]`. The coder's system prompt SHALL append each rule as a line `- <name>: <fix>` after the platform's `source_rules` list, in the listed order, built once per loop start, so every coder session of the product starts with the same prefix. The configuration SHALL refuse a list of more than 30 rules, a rule whose fix is longer than 200 characters, or an entry that is not a pair of strings, naming the entry.

#### Scenario: product rules reach the prompt {#coding-loop/FR-2187/S1}
- **GIVEN** `loop: [coder_rules: [{"kit_case", "a new test file uses LagrangeTestKit.DataCase"}]]`
- **WHEN** two coder sessions start
- **THEN** both system prompts hold the line `- kit_case: a new test file uses LagrangeTestKit.DataCase` after `raw_ecto`, and the two prompts are equal

#### Scenario: a malformed list is refused {#coding-loop/FR-2187/S2}
- **GIVEN** `loop: [coder_rules: [{"kit_case", 7}]]`
- **WHEN** the loop's configuration loads
- **THEN** it is refused naming `kit_case`

### Requirement: `coding-loop/FR-2057` - the strategist's pass

The `lagrange-strategist` skill SHALL run one pass per window (default 60 minutes) and one pass on each trigger: a red base, a host idle behind asks (`coding-loop/FR-431`), a `drift` item (`coding-loop/FR-2054`), a repeated directive (`coding-loop/FR-2042`), a health item, or an orchestrator of its operator with no ledger entry for a window. A pass SHALL read `fleet` for its operator's products and SHALL act only through the operator's interfaces: a `strategy` revision, a `direction`, or a question in the operator's batch. Each pass SHALL append one `strategy_pass` entry naming its operator, its trigger, the records it read and the actions it took. When two of the operator's orchestrators hold open work on one cause, the pass SHALL send both one direction naming the owner. After a compaction of its session, its first call SHALL read its operator's newest `strategy` entry and open directions before any other act.

#### Scenario: a red base wakes it between windows {#coding-loop/FR-2057/S1}
- **GIVEN** the last pass 20 minutes ago and a base that turns red
- **WHEN** the red verdict is recorded
- **THEN** a pass runs, and its `strategy_pass` entry names the red base as its trigger

#### Scenario: two orchestrators on one cause {#coding-loop/FR-2057/S2}
- **GIVEN** the Lagrange and Axonn orchestrators each holding an open item about the same slow check step
- **WHEN** the strategist's pass runs
- **THEN** both receive one direction naming the same owner orchestrator for that cause

#### Scenario: no strategist running {#coding-loop/FR-2057/S3}
- **GIVEN** an operator whose strategist session has stopped
- **WHEN** a `drift` item opens
- **THEN** the orchestrator answers it as `coding-loop/FR-2054` says, and no item waits on the strategist

### Requirement: `coding-loop/FR-2058` - a mistake seen twice becomes a lesson in each product and a draft

When one mistake shape shows twice, within one orchestrator or across two of its operator's products, the strategist SHALL write a lesson row in each product it touches and SHALL open or extend a draft that encodes the rule as a check, a steward policy entry or a skill edit. The shapes come from lesson repeats, reviewer findings, the operator's corrections and waste classes.

#### Scenario: a mistake in two products {#coding-loop/FR-2058/S1}
- **GIVEN** reviewer findings in Lagrange and in RESHER that a lane ran a whole suite where one package's suite sufficed
- **WHEN** the strategist's pass runs
- **THEN** each product holds a lesson row naming the shape, and one draft encodes it as a check or a policy entry

### Requirement: `coding-loop/FR-2166` - each model call is priced by its model

`loop: [budget: [prices:]]` SHALL map a model key to per-million-token prices for `input`, `output`, `cache_read`, `cache_write_5m` and `cache_write_1h`, with an optional `above: N` and a second price set of the same names that applies to every token of a call whose context (its input, cache-write and cache-read tokens) exceeds `N`. A call SHALL be priced by the longest key that is a substring of its model id. The platform defaults SHALL be `opus` input 4, output 20, cache read 0.20, writes 5.00 and 8.00; `sonnet` input 2, output 10, cache read 0.10, writes 2.50 and 4.00; `haiku` input 0.10, output 0.50, cache read 0.01, writes 0.125 and 0.20, and above 100000 input 0.50, output 2.50, cache read 0.05, writes 0.625 and 1.00. A product SHALL be able to replace or add any key. Config load SHALL refuse a negative price, an unknown price name, a missing price name, or an `above:` that is not a positive integer.

Each `turn` event SHALL carry `cost`, the sum of its calls' prices in USD, calls of a subagent included, each call priced by its own model. A call that reports no model SHALL be priced by the turn's entry model. A call on the model `<synthetic>` SHALL cost 0. A call whose model matches no key SHALL add nothing to `cost` and its tokens to `cost_unpriced_tokens`. A call's cache writes with no TTL split SHALL be priced at the one-hour rate. When the result reports `usage.output_tokens` above the sum of the calls' output, the difference SHALL be priced at the output price of the turn's entry model. `mix lagrange.loop metrics --tokens` SHALL show cost per closed task beside weighted tokens, per tier where `coding-loop/FR-2159` gives tier lines.

#### Scenario: one sonnet call priced {#coding-loop/FR-2166/S1}
- **GIVEN** a turn with one call on `claude-sonnet-5-5` of 1000 input, 2000 one-hour cache-write, 10000 cache-read and 500 output tokens, and the default prices
- **WHEN** its `turn` event is written
- **THEN** its `cost` is 0.016, and the same call on `claude-opus-5-5` gives 0.032

#### Scenario: the haiku context step {#coding-loop/FR-2166/S2}
- **GIVEN** two calls on `claude-haiku-5-5` with no cache, one of 50000 input and 1000 output tokens and one of 110000 input and 1000 output tokens
- **WHEN** they are priced with the defaults
- **THEN** the first costs 0.0055 and the second 0.0575

#### Scenario: a scout call inside a turn {#coding-loop/FR-2166/S3}
- **GIVEN** a sonnet turn whose stream holds one sonnet call, one haiku call and one call that reports no model
- **WHEN** its `turn` event is written
- **THEN** `cost` is the sonnet call priced as sonnet, plus the haiku call priced as haiku, plus the third call priced as sonnet

#### Scenario: an unknown model is counted, not guessed {#coding-loop/FR-2166/S4}
- **GIVEN** a turn whose stream holds one sonnet call, one call on `claude-fable-5-2` of 3000 input tokens, and one `<synthetic>` call, and no `fable` price key
- **WHEN** its `turn` event is written
- **THEN** `cost` is the sonnet call's price alone and `cost_unpriced_tokens` is 3000

### Requirement: `coding-loop/FR-2167` - computed cost is checked against the agent CLI's

When a turn's result reports `total_cost_usd`, its `cost_unpriced_tokens` is 0, and `total_cost_usd` differs from the turn's `cost` by more than 5% of the larger of the two, the `turn` event SHALL carry `cost_gap` with both figures, and `mix lagrange.loop metrics --tokens` SHALL list the week's turns with a gap and their share of all turns. A turn of several agent CLI invocations SHALL compare the sum of their `total_cost_usd` with its `cost`. A gap SHALL NOT stop, retry or hold a turn.

#### Scenario: a gap is recorded {#coding-loop/FR-2167/S1}
- **GIVEN** a turn whose computed `cost` is 0.016 and whose result reports `total_cost_usd` 0.020
- **WHEN** its `turn` event is written
- **THEN** it carries `cost_gap` with 0.016 and 0.020, and the turn's outcome is unchanged

#### Scenario: rounding is not a gap {#coding-loop/FR-2167/S2}
- **GIVEN** a computed `cost` of 0.0160 and `total_cost_usd` of 0.0162
- **WHEN** its `turn` event is written
- **THEN** it carries no `cost_gap`

### Requirement: `coding-loop/FR-2188` - the loop's stand is library code with a command

The loop's world, its scripted coder, the scripted agent and the replaying CLI SHALL be library modules under `Lagrange.Loop.Stand` in `lagrange_loop`. `mix lagrange.stand run [SCENARIO...]` SHALL run the named scenarios, or the whole catalog, each in a fresh scratch directory with the scripted agent. It SHALL print one line per scenario with its name, `pass` or `fail`, ticks and spent tokens, and SHALL exit non-zero when one fails.

#### Scenario: the command runs one scenario and reports it {#coding-loop/FR-2188/S1}
- **GIVEN** the catalog scenario `empty_resumed_turn`
- **WHEN** `mix lagrange.stand run empty_resumed_turn` runs
- **THEN** it prints one line naming `empty_resumed_turn`, its result and its ticks, and removes its scratch directory

### Requirement: `coding-loop/FR-2189` - no run stalls in any stand scenario

After each tick of a stand scenario, every run of the loop's store SHALL be terminal, or parked with an event naming its reason and the owner of its next step (`watch`, `person` or `orchestrator`), or SHALL have a last event younger than the scenario's `stall_ticks` (default 3). Otherwise the scenario SHALL fail, naming the run, its state, its last event and the tick. Each catalog scenario SHALL end with the state and reason it expects. The catalog SHALL hold at least: a limit refusal, an empty resumed turn, an agent CLI exiting mid-turn, a silent session, a malformed closing note, a red gate turning green, main moving mid-run, two `unknown` reviews, a disk under its floor, a database restart, a refused mirror push, and an unanswered ask.

#### Scenario: a run left waiting with no owner fails the scenario {#coding-loop/FR-2189/S1}
- **GIVEN** a scenario whose fault parks a run with no reason event
- **WHEN** `stall_ticks` ticks pass
- **THEN** the scenario fails naming the run, its state, its last event and the tick

#### Scenario: a silent session ends and frees its slot {#coding-loop/FR-2189/S2}
- **GIVEN** the scripted agent prints nothing on the second turn
- **WHEN** the scenario runs to its end
- **THEN** the run is parked with a named reason and owner, and its slot is free

#### Scenario: every catalog scenario reaches its expected end {#coding-loop/FR-2189/S3}
- **GIVEN** the catalog
- **WHEN** each scenario runs with the scripted agent
- **THEN** each ends in the state and reason it declares, and none fails the liveness check

### Requirement: `coding-loop/FR-2018` - only the runner's own prepush holds the grant

`Lagrange.Loop.Gate.check/4` SHALL run a `prepush` with
`GATEHOUSE_PREPUSH_BY` set: `loop-verdict` for the runner's finish grade,
`loop-train` otherwise (staging). Every agent turn the loop starts (coder,
planner, reviewer) SHALL run with `GATEHOUSE_PREPUSH_BY` unset, whatever the
runner's own environment holds, so an agent turn's prepush is refused.

#### Scenario: a coder turn's prepush is refused {#coding-loop/FR-2018/S1}
- **GIVEN** a runner whose own environment holds `GATEHOUSE_PREPUSH_BY=loop-train`
- **WHEN** it starts a coder turn
- **THEN** the turn's environment unsets `GATEHOUSE_PREPUSH_BY` and holds `GATEHOUSE_ACTOR=agent`, so its `mix prepush` exits 77

#### Scenario: the train's prepush is granted {#coding-loop/FR-2018/S2}
- **GIVEN** a staging train grading its head
- **WHEN** `Lagrange.Loop.Gate.check/4` runs `prepush`
- **THEN** the command's environment holds `GATEHOUSE_PREPUSH_BY=loop-train`, and the finish grade's holds `loop-verdict`

### Requirement: `coding-loop/FR-2230` - a failed proof of main keeps one repair item per sha

Each watch tick SHALL read the proof markers of the mirror the checkout's `origin` names: `lagrange-green-failed` (`deployment/FR-258`) and, when it is absent, a `<sha><TAB>failed <log>` row of `lagrange-green-full` (`deployment/FR-295`). For a recorded failure it SHALL keep one open `main_repair` item keyed `main-repair:SHA`, holding the sha, the log as its evidence and the time main turned red. An open repair item of another sha SHALL be closed with one `main_repair_superseded` event naming the newer sha, and the new item SHALL keep the older item's time main turned red. A tick that finds no recorded failure SHALL close every open repair item with one `main_repair_green` event each.

#### Scenario: a failed proof opens one item with its log {#coding-loop/FR-2230/S1}
- **GIVEN** a mirror whose `lagrange-green-failed` holds `abc123def4567890` and `/srv/prepush/x.log`
- **WHEN** the watch ticks twice
- **THEN** one open item `main-repair:abc123def4567890` names the log, and one repair session was started

#### Scenario: a failed whole proof row counts without the marker {#coding-loop/FR-2230/S2}
- **GIVEN** a mirror with no `lagrange-green-failed` and a `lagrange-green-full` row `fee1234567890<TAB>failed /srv/full.log`
- **WHEN** the watch ticks, and ticks again after the row says `passed`
- **THEN** the first tick opens the item with `/srv/full.log` and the second closes it

#### Scenario: a newer failing sha supersedes the item {#coding-loop/FR-2230/S3}
- **GIVEN** an open item of `aaa111` opened at 08:00 and a live repair session of it
- **WHEN** the marker names `bbb222` and the watch ticks at 09:00
- **THEN** the only open item is `main-repair:bbb222` with the time of 08:00, one `main_repair_superseded` event names `aaa111` and `bbb222`, and no second session starts while the first is live

#### Scenario: a green proof closes the item {#coding-loop/FR-2230/S4}
- **GIVEN** an open item of `abc123`
- **WHEN** the marker is removed and the watch ticks
- **THEN** no repair item is open and one `main_repair_green` event names `main-repair:abc123`

### Requirement: `coding-loop/FR-2231` - a repair item runs as a normal loop session

For an open repair item with no live repair session, the watch SHALL start one loop session of a generated change `repair-main-SHORT-N` (SHORT the sha's first 9 characters, N the item's session count plus one) from the branch `repair/repair-main-SHORT-N`. The branch SHALL be the base head and one commit, made without running a hook, of `openspec/changes/repair-main-SHORT-N/` holding an approved change with `skip_specs: true` and one open task that names the sha, the log and its last 40 lines, and says never to skip, quarantine or exclude a test and never to raise a timeout; the commit SHALL carry `Approved-By: runner` and `Approval-Rule: coding-loop/FR-2231`. The session SHALL be started as `Lagrange.Loop.Watch.run_unit/3` starts a change, so it runs with the loop's accounts pool, limits, gates and landing. At most one repair session SHALL be live per repository. A session whose loop converged SHALL start no other for its sha. Once two sessions of the item ended with another outcome, the watch SHALL start none for that sha and SHALL say so on the item. A start that fails SHALL be named on the item and tried on the next tick. A run continued from a named branch SHALL validate its change in that branch's tree before its first turn.

#### Scenario: the session's branch holds the approved repair change {#coding-loop/FR-2231/S1}
- **GIVEN** a base head and a proof log of 60 lines
- **WHEN** the branch of `repair-main-abc123-1` is prepared
- **THEN** its parent is the base head, the checkout is clean, its `tasks.md` holds one open task with the rule and the log's last lines, its metadata is approved, and its commit names `Approval-Rule: coding-loop/FR-2231`

#### Scenario: a landed session ends the starts, two unlanded sessions stop them {#coding-loop/FR-2231/S2}
- **GIVEN** a repair session whose loop converged, and for a newer sha two sessions that ended `waiting` and `failed`
- **WHEN** the watch ticks after each
- **THEN** the converged one starts no other, the second sha's sessions are `repair-main-def456-1` and `-2`, and the next tick starts none and records 2 failures

#### Scenario: a failed start is named and tried again {#coding-loop/FR-2231/S3}
- **GIVEN** a red marker and a start that fails with `no units`
- **WHEN** the watch ticks, then ticks with a start that works
- **THEN** the item names that the session did not start, and the second tick starts `repair-main-abc123-1`

#### Scenario: a change only the branch holds passes the preflight {#coding-loop/FR-2231/S4}
- **GIVEN** a change `r` that only the branch `repair/r` holds
- **WHEN** the runner runs `r` from that branch
- **THEN** the preflight validates `r` in a tree that holds it

### Requirement: `coding-loop/FR-2232` - the health pass alerts on a late or failed repair

The health pass (`coding-loop/FR-1616`) SHALL find, for each open `main_repair` item on the machine, `main-repair:red:REPO` when main has been red since the item's time for `loop: [health: [red_minutes:]]` (default 120) or longer, naming the time, the sha and the sessions, and `main-repair:failed:REPO` when two of its sessions ended unlanded, naming them. With `red_minutes: nil` it SHALL find no `main-repair:red:` finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`, resolved when the item closes.

#### Scenario: a late and a failed repair alert, a green main resolves both {#coding-loop/FR-2232/S1}
- **GIVEN** a repair item opened at 08:00 with `red_minutes: 120`
- **WHEN** the pass runs at 09:59 and at 10:00, then after two unlanded sessions, then after the marker is removed and the watch ticked
- **THEN** 09:59 finds no `main-repair:red:` alert, 10:00 opens it, the next pass opens `main-repair:failed:`, and the last pass resolves both

### Requirement: `coding-loop/FR-2144` - seeding a slot replaces a file already there

Seeding a slot from a warm seed (`coding-loop/FR-446`) SHALL replace a file already at a dependency's path in the slot, read only or not, with the seed's file, and SHALL copy the file only when linking it fails after that file is removed.

#### Scenario: a read-only file already in the slot is replaced by the seed's {#coding-loop/FR-2144/S1}
- **GIVEN** a seed's read-only git pack file and a read-only file of other content at its path in the slot
- **WHEN** the file is linked into the slot
- **THEN** the slot's file is the seed's, hard-linked

### Requirement: `coding-loop/FR-10177` - a harness verdict is healed and requeued, never parked

A gate verdict that exited 75, names an environment other than a wall time, or
failed naming no failing step and no finding SHALL be the harness's, never a red
of the change. At the finish gate the runner SHALL heal the slot, warming it
from the repository's checkout when a build link of it dangles, and grade it
once more. A verdict that stays the harness's SHALL requeue the change, record
`finish_requeued` and open one `harness:` item for the orchestrator, and SHALL
record no `finish_parked`. A task gate's harness retry SHALL heal the slot first.

#### Scenario: healed and passed {#coding-loop/FR-10177/S1}
- **GIVEN** a finish gate that exits 75 naming no step once, then passes
- **WHEN** the change finishes
- **THEN** the slot is healed, the gate runs again and passes, and nothing parks

#### Scenario: still the harness's {#coding-loop/FR-10177/S2}
- **GIVEN** a finish gate that fails naming no step and no finding every time
- **WHEN** the change finishes
- **THEN** the loop waits with one `finish_requeued` event, one open `harness:finish:CHANGE` item for the orchestrator, and no `finish_parked`

### Requirement: `coding-loop/FR-10178` - the watch starts a requeued change again

The watch SHALL start a change whose newest loop was requeued after the host
backoff of `coding-loop/FR-015`. On each tick it SHALL requeue the change of
each open finish question whose reason names no failing step, closing it.

#### Scenario: an old harness park is requeued {#coding-loop/FR-10178/S1}
- **GIVEN** an open `finish:C:finish_gate` question "the finish gate failed: ; log: L" of a parked loop
- **WHEN** the watch ticks, and ticks again after the backoff
- **THEN** the question is closed, the loop is requeued and the change waits, then starts

#### Scenario: a named step stays parked {#coding-loop/FR-10178/S2}
- **GIVEN** an open finish question naming a failing step
- **WHEN** the watch ticks
- **THEN** the question stays open and nothing is requeued

### Requirement: `coding-loop/FR-10179` - shared builds are the loop group's to write

A loop unit and each run the watch starts SHALL write with umask 0002, and a
seed SHALL give the loop group read and write on each entry, search where the
owner has it, and set-group-ID on each directory before a slot is seeded from it.

#### Scenario: a seed is shared {#coding-loop/FR-10179/S1}
- **GIVEN** a seed whose file is 0644, whose executable is 0755 and whose directory is 0755
- **WHEN** it is shared
- **THEN** they are 0664, 0775 and 2775

### Requirement: `coding-loop/FR-670` - a unit loop whose wait ran out exits 75 and is no crash

When a loop that its unit runs (`coding-loop/FR-262`) ends with the exit
`{:shutdown, 75}` of a wait that ran out (`coding-loop/FR-012`), the watch
SHALL record no `crashed` event and set no outcome for the loop, and the
loop's process SHALL exit with status 75 so its unit starts it again from
its branch. Every other exit or error of the run SHALL stay a crash with
its class (`coding-loop/FR-324`), and the loop SHALL end failed.

#### Scenario: a wait that ran out ends the unit with 75 {#coding-loop/FR-670/S1}
- **GIVEN** a started loop of change `c` run as its unit runs it, whose run exits `{:shutdown, 75}`
- **WHEN** the run ends
- **THEN** the process exits `{:shutdown, 75}`, the loop has no `crashed` event and no outcome

#### Scenario: any other exit is still a crash {#coding-loop/FR-670/S2}
- **GIVEN** the same loop, whose run exits `{:shutdown, 1}`
- **WHEN** the run ends
- **THEN** the loop has one `crashed` event of class `change` and its outcome is `failed`

### Requirement: `coding-loop/FR-2190` - live stand runs are opt-in and stop at their budget

`mix lagrange.stand run SCENARIO --live --budget USD` SHALL play the catalog scenario through the real agent adapter with the configured model table and the same liveness check and expected end as the scripted run. It SHALL refuse to start without both `--live` and `--budget`, when a model of the table has no price, or when `CLAUDE_CONFIG_DIR` names a loop account. It SHALL halt the session at the call whose price takes the run's spend past the budget, and report `budget`. Tests that run live SHALL carry the tag `:live`, which every suite excludes unless asked.

#### Scenario: a live run without a budget is refused {#coding-loop/FR-2190/S1}
- **GIVEN** no `--budget`
- **WHEN** `mix lagrange.stand run limit_refused --live` runs
- **THEN** it exits non-zero naming `--budget` and no agent process starts

#### Scenario: the run halts at the call that crosses the budget {#coding-loop/FR-2190/S2}
- **GIVEN** a stubbed adapter whose calls cost 0.40 each and a budget of 1.00
- **WHEN** the live run plays
- **THEN** the session halts on the third call and the report says `budget` with spend 1.20

### Requirement: `coding-loop/FR-2191` - one score for every stand and real run

`mix lagrange.stand report` SHALL score each run from the loop's store: outcome, turns, tokens and dollars per model, wall time, review send-backs, surviving mutants and liveness failures, with its source `stand:<scenario>` or `host:<loop>`. It SHALL filter by scenario, window and setting variant, compare two groups side by side with each figure's change, and mark a group of fewer than 5 runs `too few`.

#### Scenario: two variants are compared with their sizes {#coding-loop/FR-2191/S1}
- **GIVEN** 6 recorded runs with `coder_effort=medium` and 6 with `coder_effort=high`
- **WHEN** `report --compare coder_effort` runs
- **THEN** it prints both groups with their sizes, dollars per landed task and send-backs, and the change of each figure

### Requirement: `coding-loop/FR-2192` - a tuning keeps or reverts itself by its guard

`mix lagrange.stand tune KEY=VALUE --guard METRIC<=LIMIT [--runs N]` SHALL set the loop setting, which the next turn reads, and record a `tuning` event with the old value, the guard, `N` (default 10) and the baseline score. After each run that read the new value, the health pass SHALL check the guard. On a breach it SHALL restore the old value, record `tuning_reverted` and raise the finding `tuning:<key>`. After `N` runs within the guard it SHALL record `tuning_kept`. A key SHALL have at most one open tuning.

#### Scenario: a breached guard restores the old value {#coding-loop/FR-2192/S1}
- **GIVEN** a tuning of `coder_effort=low` with guard `sendbacks_per_change<=0.5`
- **WHEN** a run after it records 2 send-backs on 1 change
- **THEN** the setting is back to its old value, `tuning_reverted` is recorded and `tuning:coder_effort` is raised

#### Scenario: a tuning within its guard is kept after N runs {#coding-loop/FR-2192/S2}
- **GIVEN** a tuning with `--runs 3` and a guard none of 3 runs breaches
- **WHEN** the third run ends
- **THEN** `tuning_kept` is recorded and the new value stays

### Requirement: `coding-loop/FR-10464` - the watch records a dependent that starts without a deferred change, once

On each tick the watch SHALL keep one inbox item, addressed to the orchestrator and keyed `starts_without:CHANGE`, for each change whose roadmap row gives a dependency under a scope deferral (`verification/FR-10634`), its reason "starts without X: X deferred by the owner, HOLD" for each such dependency, and SHALL close the item once the row gives none (`coding-loop/FR-10010`).

#### Scenario: one item per dependent {#coding-loop/FR-10464/S1}
- **GIVEN** rows where `reports` starts without `goldens` and `ledger` starts without nothing
- **WHEN** two ticks record them, then a tick where `reports` starts without nothing
- **THEN** after the two ticks one open item names `reports` with "starts without goldens: goldens deferred by the owner, ..." and after the third none is open

### Requirement: `coding-loop/FR-691` - a worktree is ready before it takes a gate seat

Before a gate run takes a seat, its worktree SHALL pass a readiness check: dependencies match the lock file, the warm build is for this lock, and the disk is above the floor. When the only gap is unfetched dependencies, they SHALL be fetched and the check repeated once. Otherwise the run SHALL be refused with the cause named, without a queue ticket.

#### Scenario: unfetched dependencies are fetched before queueing {#coding-loop/FR-691/S1}
- **GIVEN** a worktree whose dependencies do not match `mix.lock`
- **WHEN** a gate run is submitted
- **THEN** the dependencies are fetched before the run takes a ticket, and the run is queued

#### Scenario: a full disk is refused at once {#coding-loop/FR-691/S2}
- **GIVEN** a host below its disk floor
- **WHEN** a gate run is submitted
- **THEN** the run is refused with the disk floor named and holds no ticket

### Requirement: `coding-loop/FR-692` - a gate run leaves no run directory behind

A gate run SHALL remove its `/tmp/gl-*` run directory when it ends green; a red run SHALL keep it, and a sweep SHALL remove such directories older than 24 hours.

#### Scenario: an orphaned run directory is swept {#coding-loop/FR-692/S1}
- **GIVEN** a `/tmp/gl-*` directory whose run ended 25 hours ago
- **WHEN** the sweep runs
- **THEN** the directory is removed

#### Scenario: a red run keeps its directory for its logs {#coding-loop/FR-692/S2}
- **GIVEN** a gate run whose suite goes red and prints a "full log at" path under its `/tmp/gl-*` directory
- **WHEN** the run ends
- **THEN** the directory and the log stay readable until the sweep, and a green run's directory is removed at its end

### Requirement: `coding-loop/FR-2169` - a check host that keeps refusing the loop raises an alert to the orchestrator and the person

The loop host's collector SHALL probe each check host of
`LAGRANGE_MIX_HOST` once per run over the loop's check-host key and write
`checkhost-HOST.txt` whole: the probe's UTC time, ssh's exit, the failure
class (`publickey` for "Permission denied (publickey)", `host-key` for a
changed or unknown host key, `timeout`, `unreachable` for exit 255 without
either, `other`, or `ok`), the time of the first failure of the current
streak and the count of consecutive failures. When the count reaches
`lagrange_health_checkhost_refusals` (3), the health pass SHALL raise
`checkhost:refused:HOST` naming the class, the first failure's time, the
count and the fix for the class (for `publickey`: authorize the loop's
fleet key on HOST or drop HOST from the loop row's `checks`), as an alert
item of `coding-loop/FR-1617` that is marked for the person channel at
once. A probe with exit 0 SHALL reset the count, and the next pass SHALL
resolve the item. A check host's probe failure SHALL never be reported as
`health:unread:HOST`.

#### Scenario: three publickey refusals raise the alert {#coding-loop/FR-2169/S1}
- **GIVEN** a stand-in ssh that prints "Permission denied (publickey)." and exits 255, and a check host `gate@130.0.0.1`
- **WHEN** the collector runs three times and the health pass runs after each
- **THEN** `checkhost-gate@130.0.0.1.txt` counts 1, 2, 3 with class `publickey`, the pass raises nothing after the first two, and after the third raises `checkhost:refused:gate@130.0.0.1` marked for the person channel, naming `publickey`, the first failure's time and the key fix

#### Scenario: a success clears the alert {#coding-loop/FR-2169/S2}
- **GIVEN** the state after S1 and a stand-in ssh that now exits 0
- **WHEN** the collector and the health pass run
- **THEN** the file says `ok` with count 0 and the item `checkhost:refused:gate@130.0.0.1` is resolved

#### Scenario: a refusing check host is not a units fault {#coding-loop/FR-2169/S3}
- **GIVEN** a collector directory holding `checkhost-gate@130.0.0.1.txt` with three failures and `unread-gate@130.0.0.1.txt`
- **WHEN** the health pass runs
- **THEN** it raises `checkhost:refused:gate@130.0.0.1` and no `health:unread:gate@130.0.0.1`

### Requirement: `coding-loop/FR-2132` - a seat under 90% busy while work waits raises one item

When a seat's coding share (`coding-loop/FR-562`) over the last 60 minutes is under 90% and no idle minute of that
window counts under `no_work`, the loop SHALL open one inbox item keyed `seat-busy:SEAT` naming the share, the idle
slot-minutes by cause and the cause with the most. It SHALL not open a second item for the seat while one is open, and
SHALL close it at the first tick whose 60-minute share is at least 90%.

#### Scenario: gate waits under a busy target open one item {#coding-loop/FR-2132/S1}
- **GIVEN** a seat of target 4 at target for 60 minutes, with 30 idle slot-minutes under `gate_wait` and none under `no_work`
- **WHEN** the watch ticks twice
- **THEN** one item `seat-busy:SEAT` names a share of 87%, 30 minutes under `gate_wait` and `gate_wait` as the top cause

#### Scenario: no work holds the item back {#coding-loop/FR-2132/S2}
- **GIVEN** the seat of S1 with one of its idle minutes under `no_work`
- **WHEN** the watch ticks
- **THEN** no `seat-busy` item is opened

#### Scenario: the item closes at 90% {#coding-loop/FR-2132/S3}
- **GIVEN** the item of S1 and a following 60 minutes with 20 idle slot-minutes of 240
- **WHEN** the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-12244` - a loop command's answer stays within one bound

Every answer of the MCP server of `coding-loop/FR-009`, whether the command
ran here or on a host over SSH, and the text `mix lagrange.loop status`
prints, SHALL be at most 16384 bytes. An answer within the bound SHALL be
passed on unchanged. A longer one SHALL open with its size and the shell
command that prints it all, then give each of its sections with the number
of its lines, rows from both ends and a `+N more` line for the rows left
out; a JSON answer SHALL stay JSON, with the members left out counted under
`bounded`. `mix lagrange.loop status --section TITLE` SHALL print one
section in full and refuse an unknown one, naming those there are. A
command run in a shell with `--json` SHALL print the complete JSON.

#### Scenario: a long status {#coding-loop/FR-12244/S1}
- **GIVEN** 65 holds and 500 waiting questions, so that the report is over the bound
- **WHEN** `status`, `status --section holds`, `status --section nothing` and `status --json` run in a shell
- **THEN** the first is within the bound with the count of the holds and the command that lists them, the second prints all 65, the third is refused naming the sections, and the fourth is complete JSON

#### Scenario: a tool's answer {#coding-loop/FR-12244/S2}
- **GIVEN** the same repository and an inbox over 200000 bytes
- **WHEN** the tool `inbox` is called, and a tool answers with JSON over the bound
- **THEN** both answers are within the bound and name the shell command that prints them whole, and the second is JSON that counts its missing members

#### Scenario: an answer over SSH {#coding-loop/FR-12244/S3}
- **GIVEN** a host over SSH whose command prints 5000 lines and exits 3
- **WHEN** the tool is called
- **THEN** the answer is within the bound, names the ssh command, and holds the first lines and the exit status

#### Scenario: any text {#coding-loop/FR-12244/S4}
- **GIVEN** random texts, with and without sections, and random JSON objects
- **WHEN** each is bounded
- **THEN** the result is valid UTF-8 within the bound, a text already within it is unchanged, and JSON stays JSON

### Requirement: `coding-loop/FR-12245` - the cost gaps of the token report are one line

`mix lagrange.loop metrics --tokens` SHALL print the turns with a cost gap
(`coding-loop/FR-2167`) as one line: their count, their share of all turns,
the three with the largest difference and the command that lists them all.
With `--gaps` it SHALL also print one line per turn with a gap. `--json`
SHALL hold every one.

#### Scenario: eighty gaps {#coding-loop/FR-12245/S1}
- **GIVEN** 80 turns with a cost gap, three of them larger than the others
- **WHEN** the token report is printed without and with `--gaps`
- **THEN** the first holds one line with the count, the share, the three largest and the command, and the second 80 further lines

### Requirement: `coding-loop/FR-12246` - a finish item closes once its change is archived on main

The pass that withdraws the runs of a change archived on `main`
(`coding-loop/FR-738`) SHALL close every open item whose key starts with
`finish:` and whose change is archived there, with the reason and the
commit it read.

#### Scenario: archived elsewhere {#coding-loop/FR-12246/S1}
- **GIVEN** an open "cannot be archived" item of change `155` and one of change `55`
- **WHEN** `155` is archived on `main` and the pass runs
- **THEN** the item of `155` is closed naming the commit, and the item of `55` stays open

### Requirement: `coding-loop/FR-10237` - every tree copy asks for a clone first through one helper

A copy of a build or dependency tree (the lane's `_build` and `deps` at `gatehouse.lane.new`, a hand-back trial, a
commit gate's shadow, a task gate's snapshot, a repeat run's base worktree) SHALL go through
`Gatehouse.Clone.copy/3`, which asks `cp` for a clone first (`--reflink=auto` on Linux, `-c` on macOS) and, when that
`cp` fails, removes the partial target and makes a plain `cp -p -R` copy. The copy SHALL never fail over the clone.

#### Scenario: a task gate's snapshot asks for a clone first {#coding-loop/FR-10237/S1}
- **GIVEN** a worktree with a `_build` and a `cp` on `PATH` that logs its arguments
- **WHEN** a task gate takes its snapshot on Linux
- **THEN** the first `cp` call starts with `--reflink=auto -p -R` and carries no `-c`

#### Scenario: a refused clone ends as a plain copy {#coding-loop/FR-10237/S2}
- **GIVEN** a `cp` that refuses `-c` and `--reflink` after leaving a partial target
- **WHEN** `Gatehouse.Clone.copy/3` copies a tree
- **THEN** it returns status 0, the target holds the tree, and nothing of the partial target is left

### Requirement: `coding-loop/FR-10238` - the doctor names copies that are full copies

`mix lagrange.loop doctor` SHALL probe the loop root once per process with `cp --reflink=always` (`-c` on macOS) of a
scratch file there, and when it fails SHALL print `copies: warning: copies are full copies on FSTYPE (ROOT)`. The
finding SHALL refuse no loop start and leave no scratch file.

#### Scenario: a loop root without reflink is named {#coding-loop/FR-10238/S1}
- **GIVEN** a loop root where `cp --reflink=always` fails
- **WHEN** the start checks run with that root
- **THEN** `copies` is a warning naming "copies are full copies on" and the root, and no probe file is left

#### Scenario: a loop root that clones says nothing {#coding-loop/FR-10238/S2}
- **GIVEN** a loop root where `cp --reflink=always` succeeds
- **WHEN** the start checks run with that root
- **THEN** `copies` is ok

### Requirement: `coding-loop/FR-2257` - a host with no `lanes` counts its seat at the watch's run limit

When neither the host profile (`coding-loop/FR-140`) nor the product's `loop:` settings set `lanes`, the seat's lanes
(`coding-loop/FR-561`) SHALL be the run limit the watch obeys at that tick, and its `lanes_min` SHALL equal it, so the
watch records the seat's tick and the figures of `coding-loop/FR-562`, the refill of `coding-loop/FR-563` and the items
of `coding-loop/FR-564` and `coding-loop/FR-2132` hold on every host. Each tick record SHALL name where its lanes came
from: `profile`, `loop` or `limit`. A profile or `loop:` value for `lanes` SHALL keep its meaning and its place.

#### Scenario: no lanes anywhere records the tick at the limit {#coding-loop/FR-2257/S1}
- **GIVEN** no host profile `lanes`, no `loop: [lanes:]`, a run limit of 6 and 4 running loops
- **WHEN** the watch ticks
- **THEN** it records one seat tick with lanes 6, target 6, running 4, 2 idle slots under one cause, and lanes from `limit`

#### Scenario: a profile value keeps its place {#coding-loop/FR-2257/S2}
- **GIVEN** a host profile with `lanes: 3` and a run limit of 6
- **WHEN** the watch ticks
- **THEN** the tick record holds lanes 3 from `profile`, and no fourth loop starts

### Requirement: `coding-loop/FR-2160` - a coder may start the scout, a read-only subagent on a cheap model

The coder's tool list SHALL include `Agent`. The coder's argv SHALL define one agent, `scout`, with the tools `Read`, `Grep` and `Glob` and the model of `loop: [models: [scout:]]`, default `"haiku"`, and the turn's environment SHALL set the CLI's subagent model to the scout's. The loop's `PreToolUse` hook of `coding-loop/FR-481` SHALL deny an `Agent` call whose `subagent_type` is not `scout`, whatever agent types the CLI builds in or the checkout's `.claude/agents/` defines, because permission rules do not bind under the loop's permission mode. The scout's prompt SHALL cap it at eight files read and an answer of at most 300 words with file:line references. The coder's system prompt SHALL tell it to give the scout any question that needs more than three files read. Only coder turns and turns another requirement names (the brief of `coding-loop/FR-2164`) SHALL get the scout; reviewer turns and the planner's plan turns SHALL get none of this. `loop: [models: [scout: nil]]` SHALL drop the scout from every turn. Config load SHALL refuse a scout model it does not validate.

#### Scenario: the coder's argv and environment {#coding-loop/FR-2160/S1}
- **GIVEN** a coder turn under the default settings
- **WHEN** its argv and environment are built
- **THEN** `--tools` holds `Agent`, `--agents` defines `scout` with `Read,Grep,Glob` and `haiku`, the `PreToolUse` hook is present, and the subagent model variable is `haiku`; a reviewer turn's argv holds none of these

#### Scenario: an agent other than the scout is denied {#coding-loop/FR-2160/S3}
- **GIVEN** a coder turn in a checkout whose `.claude/agents/` defines `writer` with the `Edit` tool
- **WHEN** the coder calls `Agent` with `subagent_type` `writer`, then with `general-purpose`, then with `scout`
- **THEN** the hook denies the first two with a reason naming `scout` and allows the third

#### Scenario: a product's scout model {#coding-loop/FR-2160/S2}
- **GIVEN** `loop: [models: [scout: "sonnet"]]`
- **WHEN** a coder turn's argv is built
- **THEN** the scout and the subagent model variable name `sonnet`

### Requirement: `coding-loop/FR-2161` - the scout's calls and tokens are recorded apart

The `turn` event SHALL record the calls and token classes of stream events that carry a parent tool use id as `scout` figures, apart from the coder's, and `metrics --tokens` SHALL give them rows of role `scout`, with the count of scout calls whose context exceeded 100 000 tokens. When the stream's `result.usage` already holds the subagent's tokens, the coder's figures SHALL be that total minus the scout's; when it does not, the coder's figures SHALL be the total as reported. Which case holds SHALL come from the recorded stream of the agent CLI version the loop runs, not from a guess.

#### Scenario: a recorded stream with a scout call {#coding-loop/FR-2161/S1}
- **GIVEN** a recorded coder stream in which the coder starts the scout once and the scout makes three calls
- **WHEN** its turn figures are taken
- **THEN** `scout_calls` is 3, the scout's token classes are the sum of its calls, and the coder's figures hold none of them

### Requirement: `coding-loop/FR-2162` - coder sessions keep what varies out of the cached prefix

The coder's argv SHALL carry `--exclude-dynamic-system-prompt-sections`, and the coder's settings SHALL set `CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS` to `1`, `CLAUDE_CODE_PROMPT_CACHE_TTL` to `1h` and `BASH_MAX_OUTPUT_LENGTH` to `loop: [bash_output_chars:]`, default `15000`, beside the variables they set today.

#### Scenario: the defaults {#coding-loop/FR-2162/S1}
- **GIVEN** a coder turn under the default settings
- **WHEN** its argv and settings are built
- **THEN** the argv holds `--exclude-dynamic-system-prompt-sections`, and the settings' `env` holds the three variables with `1`, `1h` and `15000` and still holds `BASH_DEFAULT_TIMEOUT_MS`

#### Scenario: a product's output cap {#coding-loop/FR-2162/S2}
- **GIVEN** `loop: [bash_output_chars: 40000]`
- **WHEN** the settings are built
- **THEN** `BASH_MAX_OUTPUT_LENGTH` is `40000`

### Requirement: `coding-loop/FR-495` - a lane's push to `server` is one gated command

`mix gatehouse.lane.push [PATH]` SHALL push the lane at PATH (the checkout
it runs in when none is given) only when all of these hold: HEAD is on a
branch named `lane/` followed by a name, never `main`, `master`, another
prefix or a detached head; the worktree has no uncommitted or untracked
file; and the verdict record holds an `ok` `precommit` verdict for HEAD's
tree. Each failed condition SHALL end the command with exit 1, the fix
named and nothing pushed. It SHALL then run one plain `git push server
HEAD:refs/heads/BRANCH`, BRANCH being the lane branch, with no `--force`,
no `--no-verify`, no other remote and no other ref, and it SHALL accept no
argument that changes them. A push the remote rejects as a non-fast-forward
SHALL end with exit 1 naming the remote branch's sha, without a rebase or
a force. On success it SHALL print the lane's hand-back block from its
report (`coding-loop/FR-153`) preceded by the pushed head and branch, and
a second run on a head `server` already holds SHALL push nothing, print
the block and exit 0.

#### Scenario: only a lane branch is pushed {#coding-loop/FR-495/S1}
- **GIVEN** a checkout on `main`, one on `feature/x` and one with a detached head, each clean with a green `precommit` verdict
- **WHEN** `mix gatehouse.lane.push` runs in each
- **THEN** each exits 1 naming `lane/` and `mix gatehouse.lane.new`, and no recorded `git` call is a `push`

#### Scenario: uncommitted work is refused {#coding-loop/FR-495/S2}
- **GIVEN** a lane with a green verdict whose worktree holds a modified tracked file and an untracked `lib/new.ex`
- **WHEN** the command runs
- **THEN** it exits 1 naming both paths, and no recorded `git` call is a `push`

#### Scenario: the gate must be green for this tree {#coding-loop/FR-495/S3}
- **GIVEN** three clean lanes: one with no `precommit` verdict, one whose last verdict is `failed` with a finding, one whose `ok` verdict is for an earlier tree
- **WHEN** the command runs in each
- **THEN** each exits 1 naming `mix precommit`, the second prints its finding, and no recorded `git` call is a `push`

#### Scenario: one fixed push {#coding-loop/FR-495/S4}
- **GIVEN** a clean lane `lane/x` with an `ok` `precommit` verdict for its tree, a `server` remote and an `origin` remote
- **WHEN** the command runs with a `git` that records its argument lists
- **THEN** exactly one recorded call is a `push`, its arguments are `push server HEAD:refs/heads/lane/x`, `server`'s `lane/x` is HEAD, `origin` is untouched, and a run with `--force`, `--remote` or `--branch` exits 1 before any push

#### Scenario: a moved branch is not forced {#coding-loop/FR-495/S5}
- **GIVEN** a lane whose `lane/x` on `server` holds a commit HEAD lacks
- **WHEN** the command runs
- **THEN** it exits 1 naming that sha, `server`'s branch is unchanged, and no recorded call is a `rebase`, `merge` or a push with `--force`

#### Scenario: the hand-back block and a second run {#coding-loop/FR-495/S6}
- **GIVEN** a lane with task 1.1 ticked with its evidence lines, pushed by the command once
- **WHEN** the command runs a second time
- **THEN** it exits 0 after the second run with no `push` call, and both runs print `Head:` with HEAD's full sha and `lane/x`, the task line of 1.1 and a `Pushed:` line naming `server`

### Requirement: `coding-loop/FR-496` - the lane protocol ends a lane with the push command

The lane protocol skill SHALL direct a lane to finish by running `mix
gatehouse.lane.push` after its last commit and its one `mix precommit`,
SHALL say that this command is the push the orchestrator requests, and
SHALL keep every other `git push`, force and remote branch delete
forbidden. The orchestrator's lane reference SHALL say a lane that ran the
command is pushed, SHALL direct the orchestrator to read the pushed head
from `mix gatehouse.lane.report` and SHALL NOT direct it to push a lane
branch by hand.

#### Scenario: the lane protocol {#coding-loop/FR-496/S1}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `references/handback.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.push`, say it is the requested push, still forbid any other push, force and remote delete, stay under 200 lines in `SKILL.md` and hold no Cyrillic

#### Scenario: the orchestrator's lane reference {#coding-loop/FR-496/S2}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md`
- **WHEN** a test reads it
- **THEN** it names `mix gatehouse.lane.push` and `mix gatehouse.lane.report`, and holds no line that tells the orchestrator to run `git push` for a lane branch

### Requirement: `coding-loop/FR-887` - `metrics --autonomy` prints the loop's autonomy vitals with their targets

`mix lagrange.loop metrics --autonomy [--days N] [--json]` SHALL print, per
repository and in total over the last N days (default 7): hand acts per
day; the longest and the current stretch with no hand act in hours;
stalled run hours per day by cause class; the share of closed asks and of
lifted holds the loop closed itself; and the median minutes to recover
after a host overload, a base divergence and a loop process death. Each
figure SHALL carry its target from the `vitals` loop settings and a `!`
when it misses it. `--json` SHALL give the same figures as one map per
repository and a total.

#### Scenario: hand acts and their longest gap {#coding-loop/FR-887/S1}
- **GIVEN** 3 `act` events by the orchestrator at 00:00, 01:00 and 10:00 of one day and none after, read at 12:00
- **WHEN** `metrics --autonomy --days 1` runs
- **THEN** it prints hand acts per day 3, longest stretch 9 h, current stretch 2 h, and `!` on hand acts per day under the default target 2

#### Scenario: the share closed by the loop {#coding-loop/FR-887/S2}
- **GIVEN** 4 closed asks, one closed with no `decided_surface` and three by a hand command, and 2 lifted holds, one lifted by `loop`
- **WHEN** `metrics --autonomy --json` runs
- **THEN** the total holds `asks_closed_by_loop` 0.25 and `holds_lifted_by_loop` 0.5

#### Scenario: stalled hours by class {#coding-loop/FR-887/S3}
- **GIVEN** one ask open 120 min whose reason says `the base main moved and conflicts` and one open 60 min whose reason matches no pattern
- **WHEN** `metrics --autonomy --json` runs
- **THEN** `stalled_run_h` holds `git/base sync` 2.0 and `other` 1.0

### Requirement: `coding-loop/FR-2157` - one table maps a task's tier to its model and effort

`loop: [tiers: [NAME: entry]]` SHALL map a tier to a model entry of `coding-loop/FR-022`, a keyword of such entries by blast radius, or `:runner`; a radius keyword that names only some radii SHALL take the others from that tier's default. The platform defaults SHALL be `gate: :runner`, `mechanical: [model: "haiku", effort: "medium"]`, `standard: [model: "sonnet", effort: "medium"]` and `deep: [model: "opus", effort: "high"]`, and a product's `.gatehouse.exs` SHALL be able to replace any of them. The planner entry SHALL default to `[model: "opus", effort: "high"]`. A coder turn of a tiered task SHALL launch on its tier's entry, whatever `loop: [models: [coder:]]` names; a task with no tier or an unknown one SHALL launch on the radius's coder entry of `coding-loop/FR-022`. `loop: [models: [mechanical:]]` of `coding-loop/FR-1952`, when the product sets it, SHALL stand for the `mechanical` entry; the configuration SHALL no longer give that key a default.

The review of a change SHALL launch on a model other than the one that wrote most of its code, chosen by the highest tier any covered task last ran at: `deep`, or any task with no tier, on the reviewer entry of `coding-loop/FR-022` (today the fallback entry, sonnet, unless a product sets `reviewer:`); `standard` on `loop: [models: [standard_reviewer:]]`, default `[model: "opus", effort: "medium"]` and `effort: "high"` for a `critical` change; `gate` or `mechanical` alone as `coding-loop/FR-2165` sets. Config load SHALL refuse a `standard_reviewer` on the model of the `standard` entry, as it refuses a reviewer on the coder's or planner's model.

A batch SHALL hold tasks of one tier: a task of another tier SHALL end it, and which ready task comes next SHALL stay as the scheduler chooses today. A task whose check failed twice on its tier, counted per task and per tier from the event log so a restart keeps the count, SHALL launch one tier up, `mechanical` to `standard` and `standard` to `deep`, before the `repairs:` limit can end it; the count SHALL not depend on which models the entries name. The short-window fallback of `coding-loop/FR-1877` SHALL apply to `gate` and `mechanical` tasks only, read from the tier, and SHALL never move a task to a dearer model than its tier's. `--model` on `mix lagrange.loop` SHALL replace the model of the `standard` entry and of untiered coder turns only; the planner, the reviewers, the scout, the brief and the `deep` and `mechanical` entries SHALL ignore it. Config load SHALL refuse a tier entry naming a model it does not validate, naming the tier.

#### Scenario: each tier on its entry {#coding-loop/FR-2157/S1}
- **GIVEN** a `coupled` change with tasks tiered `mechanical`, `standard` and `deep`, a task with no tier, and no `tiers:` setting
- **WHEN** the loop launches them
- **THEN** the launch records name `haiku`/`medium`, `sonnet`/`medium`, `opus`/`high`, and the radius's coder entry, configuration loads without an independence error, and the change's review launches on the reviewer entry because a task has no tier

#### Scenario: a standard change gets the opus reviewer {#coding-loop/FR-2157/S5}
- **GIVEN** a `coupled` change whose tasks are tiered `mechanical` and `standard`, and no reviewer settings
- **WHEN** its review launches
- **THEN** the launch record names `opus`/`medium`; with one `deep` task added it names the reviewer entry instead

#### Scenario: a product's override {#coding-loop/FR-2157/S2}
- **GIVEN** `loop: [tiers: [mechanical: [model: "haiku", effort: "low"], deep: [critical: [model: "opus", effort: "max"]]]]`
- **WHEN** a `mechanical` task, a `deep` task of a `critical` change and a `deep` task of a `coupled` change launch
- **THEN** they run on `haiku`/`low`, `opus`/`max` and `opus`/`high` (the `coupled` radius taken from the default), and the other tiers keep their defaults

#### Scenario: batches end at a tier change {#coding-loop/FR-2157/S3}
- **GIVEN** tasks 1.1 and 1.2 `mechanical`, 2.1 `standard`, 2.2 `mechanical`, all ready, and `batch_tasks: 6`
- **WHEN** the loop forms batches
- **THEN** no batch holds tasks of two tiers and 2.1 runs in a batch of its own

#### Scenario: escalation and the operator's model {#coding-loop/FR-2157/S4}
- **GIVEN** a `standard` task whose check failed twice, the loop restarted between the two failures, and a run started with `--model sonnet`
- **WHEN** its next turn launches, a `mechanical` task launches and the planner launches
- **THEN** the first runs on the `deep` entry and the record names both models; the `mechanical` task runs on its own entry and the planner on `opus`/`high`, neither on `--model`

### Requirement: `coding-loop/FR-2158` - a gate task runs with no model turn

For a task of tier `gate` whose entry is `:runner`, the runner SHALL take the backticked commands of its `Verify:` line, or else of its text, and run them only when every one is a `mix` task the checkout defines (`Gatehouse.OpenSpec.Ready.defined/1`) or `openspec validate`, with plain arguments: no `&&`, `;`, pipe, redirection or substitution. It SHALL run them without a shell, in the task's worktree and on the check seat its other gate runs use. When all exit 0 it SHALL tick the task with the commands and their last output lines as its note, commit it through the task commit, and record a `turn` event with zero tokens and role `runner`. When one fails, that SHALL count as one failed check and the runner SHALL launch a coder turn of tier `standard` on the same task with the failing command and its output in the brief. A task that names no command, or any command outside that set, SHALL launch a `mechanical` coder turn, and the runner SHALL record `gate_text` naming what it refused to run.

#### Scenario: green gate commands tick the task {#coding-loop/FR-2158/S1}
- **GIVEN** task 4.1 `{tier: gate}` whose text runs `mix format --check-formatted` and `mix openspec.check`, both green
- **WHEN** the loop reaches it
- **THEN** the task is ticked with both commands in its note, no agent CLI is started, and one `turn` event with role `runner` and 0 tokens is recorded

#### Scenario: a red gate command goes to a model {#coding-loop/FR-2158/S2}
- **GIVEN** the same task with `mix openspec.check` red
- **WHEN** the loop reaches it
- **THEN** a coder turn launches on the `standard` entry with the command and its output in the brief, and the task stays open

#### Scenario: a command outside the set goes to a model {#coding-loop/FR-2158/S3}
- **GIVEN** task 4.1 `{tier: gate}` whose `Verify:` line holds `mix openspec.check` and `rm -rf _build && mix test`
- **WHEN** the loop reaches it
- **THEN** no command runs on the runner, a `gate_text` event names `rm -rf _build && mix test`, and a coder turn launches on the `mechanical` entry

### Requirement: `coding-loop/FR-2159` - token figures per tier

`metrics --tokens` (`coding-loop/FR-2107`) SHALL add the tier and role to each row and, for each tier over its last 20 closed tasks, print the weighted tokens per closed task, the cost per closed task when `turn` events carry `cost`, the first-pass share (closed with no failed check) and the escalations of `coding-loop/FR-2157`. A task SHALL count under the tier it started at. Tier lines and the share of coder turns per model SHALL count turns of role `coder` only; `runner`, `brief`, `scout`, planner and reviewer turns SHALL have lines of their own.

#### Scenario: the tier lines {#coding-loop/FR-2159/S1}
- **GIVEN** closed tasks of tiers `mechanical` and `standard`, one `mechanical` task escalated after two failed checks
- **WHEN** the report is taken
- **THEN** each tier has one line with its weighted tokens per closed task, first-pass share and escalation count, and the escalated task counts once, under `mechanical`

### Requirement: `coding-loop/FR-497` - the steward runs one pass in shadow

`mix lagrange.loop steward --dry-run` SHALL decide each policy entry and
trigger an act pass would consider by the same reads and checks, the
model's pick of a listed option and a converge's read-only check included.
It SHALL record each decision on standard output and as a decision-log row
marked shadow, naming the policy entry, the trigger row, the outcome (the
action and the option picked, an escalation and its kind, or a skip), the
command it would run, and why. It SHALL run no verb that changes the
repository, the host or the loop: no land, rerun, deploy, approve, answer
or converge, no write of the steward's state, no verdict-stream row, no
digest entry and no alert. A held steward's shadow pass SHALL name the hold
and still record each decision. An act pass after a shadow pass SHALL take
the same triggers it would have taken had the shadow pass not run.

#### Scenario: a shadow pass decides as an act pass {#coding-loop/FR-497/S1}
- **GIVEN** a policy that allows landing the batches of `product` and converging only its `loop_host` role, a green prepush row of a batch naming `lane/a`, and a converge row whose `--check` also changes the `firewall` role
- **WHEN** `mix lagrange.loop steward --dry-run` runs
- **THEN** its output and the decision log each hold one shadow record that would land the batch with the land command, and one that would escalate the converge as outside the policy naming `firewall`, and no land or converge ran

#### Scenario: a shadow pass leaves nothing behind {#coding-loop/FR-497/S2}
- **GIVEN** the policy and rows of S1
- **WHEN** a shadow pass runs and then a pass without `--dry-run`
- **THEN** the state file, the verdict stream and the inbox are byte for byte what they were before the shadow pass, and the act pass lands the batch once and escalates the converge once

#### Scenario: the model pick in shadow {#coding-loop/FR-497/S3}
- **GIVEN** a policy entry that answers an overflow ask with one of `continue`, `split` or `rewrite`, an ask row of a run, and a model that picks `split`
- **WHEN** a shadow pass runs
- **THEN** the model is asked once, the record names `split` and the answer command it would run, and the run's ask is not answered

#### Scenario: a held steward in shadow {#coding-loop/FR-497/S4}
- **GIVEN** a steward held by `mix lagrange.loop pause --steward --by orchestrator`, and the policy and rows of S1
- **WHEN** a shadow pass runs
- **THEN** its first record names the hold and the orchestrator who placed it, the land and converge records follow, and the hold is still in place

### Requirement: `coding-loop/FR-2044` - the health pass names a draft whose tests landed

The health pass SHALL open one alert item `landed-draft:REPO:CHANGE` for each open change with `status: draft` in the checked-out base of repository `REPO` that has at least one scenario id cited by a `@tag scenario:` test of that base. The item SHALL name the cited and total scenario counts and the citing test files, and its act SHALL name the reconcile order: approve, then tick the tasks whose cited tests are green, or drop the draft. The item SHALL be opened once, kept while the change stays a draft and resolved by the first health pass after the change is approved, archived or deleted.

#### Scenario: a draft with cited scenarios opens one item {#coding-loop/FR-2044/S1}
- **GIVEN** a base whose open draft `c` has scenarios `S1` and `S2`, and a test on the base tagged `scenario: "<cap>/FR-N/S1"` for `c`'s `S1`
- **WHEN** the health pass runs twice
- **THEN** one item `landed-draft:REPO:c` is open, naming 1 of 2 scenarios cited and the test's file

#### Scenario: a draft with no cited scenario opens nothing {#coding-loop/FR-2044/S2}
- **GIVEN** a base whose open draft `d` has scenarios no test on the base cites
- **WHEN** the health pass runs
- **THEN** no `landed-draft` item names `d`

#### Scenario: approving the change resolves its item {#coding-loop/FR-2044/S3}
- **GIVEN** the open item `landed-draft:REPO:c` of S1
- **WHEN** `c` is approved on the base and the health pass runs
- **THEN** the item is resolved

### Requirement: `coding-loop/FR-324` - a crash has a class, platform or change

`Watch.guarded/5` SHALL record, with the `crashed` event and on the loop,
a `class`. The class SHALL be `platform` when the exception is an
`UndefinedFunctionError`, a `FunctionClauseError`, a `KeyError` or a
`:badfun` error whose first stacktrace frame is a module of the Lagrange packages, when the run's
process ended with reason `:killed`, when the loop's unit ended with
result `oom-kill` or `signal` (`coding-loop/FR-273`), or when the
exception or exit reason is `:enospc` or its message holds `no space
left on device` in any case. Every other exception SHALL be class
`change`. A crash of class `change` SHALL end the loop `failed`; the
watch SHALL start the change again only as `coding-loop/FR-665` retries
a failed change, or once `resume --change` hands it back
(`coding-loop/FR-609`).

#### Scenario: an undefined loop function is a platform crash {#coding-loop/FR-324/S1}
- **GIVEN** a run that raises `UndefinedFunctionError` for `Lagrange.Loop.Git.start_point/3`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: any other exception is a crash on merits {#coding-loop/FR-324/S2}
- **GIVEN** a run that raises `RuntimeError` "boom"
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the class is `change`, the loop is `failed`, and the next tick starts nothing and its wait line names when the change retries (`coding-loop/FR-665`)

#### Scenario: a missing key in a loop module is a platform crash {#coding-loop/FR-324/S3}
- **GIVEN** a run that raises `KeyError` for key `:proofs` with first frame `Lagrange.Loop.Preflight.shared/2`
- **WHEN** `Watch.guarded/5` rescues it
- **THEN** the `crashed` event and the loop carry class `platform`

#### Scenario: a full disk is a platform crash {#coding-loop/FR-324/S4}
- **GIVEN** one run that raises `File.Error` with reason `:enospc`, and another that raises a `RuntimeError` whose message holds `fatal: write error: No space left on device`
- **WHEN** `Watch.guarded/5` rescues each
- **THEN** both `crashed` events and both loops carry class `platform`

### Requirement: `coding-loop/FR-325` - a platform crash is started again on changed code or after a backoff, at most three times

The tick SHALL NOT count a loop that ended `failed` with a `crashed` event
of class `platform` as the change's finished loop while fewer than 3
such loops of the change exist and either the code identity of
`coding-loop/FR-310` differs from the one recorded in the event, or the
backoff has passed: 10 minutes after the crash, doubling for each earlier
platform crash of the change, at most 60 minutes. The next loop SHALL start
from the branch of the newest crashed loop, as for an orphaned change
(`coding-loop/FR-015`), within the usual limits, locks and holds. Until
then the tick SHALL wait with the crash class and the time of the next
try.

#### Scenario: changed code starts it again {#coding-loop/FR-325/S1}
- **GIVEN** a change whose only loop ended `failed` with a `platform` crash recorded under identity A, and the identity now reads B
- **WHEN** the watch ticks
- **THEN** a new loop of the change starts from the crashed loop's branch

#### Scenario: the same code waits for the backoff {#coding-loop/FR-325/S2}
- **GIVEN** the same crash with the identity still A, read 3 minutes after the crash and again 11 minutes after
- **WHEN** the watch ticks at each time
- **THEN** the first tick starts nothing and the wait line names the class and the next try; the second starts the loop

### Requirement: `coding-loop/FR-326` - after the limit the watch asks once and `status` shows the class

When a change has 3 platform crashes and the third is finished, the watch
SHALL open one inbox item addressed to the person that names the change,
the count, the first line of the last error and the command `mix
lagrange.loop run CHANGE --from RUN`, and SHALL NOT open a second for the
same change. `mix lagrange.loop status` SHALL print the class of a crashed
loop after its outcome, as `failed (platform crash)`.

#### Scenario: the third platform crash asks once {#coding-loop/FR-326/S1}
- **GIVEN** a change with three finished loops, each `failed` with a `platform` crash
- **WHEN** the watch ticks twice
- **THEN** no loop starts, exactly one item names the change, the count and the command, and `status` prints `failed (platform crash)` for each loop

### Requirement: `coding-loop/FR-346` - a change left in-progress with no live run is resumed or reported with its dependants

The watch SHALL treat a change as orphaned in progress when its metadata
on the base reads `in-progress`, it is not archived, and it has no live
loop or plan run. Such a change SHALL be startable by the tick as an
approved change is (`coding-loop/FR-015`), under the same limits, locks,
holds and claims, when it has at least one finished code loop and every
finished code loop besides refused ones ended `orphaned` or `failed` with a
`crashed` event of class `platform` (`coding-loop/FR-324`), fewer than 3 of
them; the new loop SHALL start from the branch of the newest of those
loops that still exists, as `coding-loop/FR-015` does, and its start event
SHALL name that branch. For any other orphaned in-progress change (no
loop at all, a loop that ended for another reason, or the limit of 3
reached) the watch SHALL NOT start it, SHALL keep one inbox item for the
orchestrator naming the change, the changes that depend on it and wait,
and the command `mix lagrange.loop run CHANGE --from RUN` (without
`--from` when it has no loop), and SHALL close the item once the change
has a live run or is archived. The wait line of each dependant, and
`mix lagrange.loop status`, SHALL name the orphaned change as the reason,
not only that the dependency is open.

#### Scenario: an in-progress change whose run was killed resumes {#coding-loop/FR-346/S1}
- **GIVEN** change B with status `in-progress` on the base, one code loop whose owner process is gone and whose branch holds B's first closed task, and change C approved with `depends_on: [B]`
- **WHEN** the watch ticks
- **THEN** it starts a loop of B from the old branch, names the branch in the start event, and C waits with a line that names B

#### Scenario: an orphan it will not start is reported with its dependants {#coding-loop/FR-346/S2}
- **GIVEN** change B `in-progress` on the base with no loop at all (or whose only loop ended `failed` with a crash of class `change`), and approved changes C and D depending on B
- **WHEN** the watch ticks twice
- **THEN** it starts no loop of B, exactly one orchestrator inbox item names B, C, D and the `mix lagrange.loop run B` command, and the wait lines of C and D name B as an in-progress change with no live run

#### Scenario: the limit and the end of the item {#coding-loop/FR-346/S3}
- **GIVEN** change B `in-progress` whose three code loops were each orphaned, with an inbox item open for it
- **WHEN** the watch ticks, and then a person runs `mix lagrange.loop run B --from RUN` and the watch ticks again
- **THEN** the first tick starts no loop of B and keeps the one item; after the manual run starts, the next tick closes the item

### Requirement: `coding-loop/FR-2633` - the units collector measures a seat at most once an hour

The units collector SHALL measure each lane-gate seat of `coding-loop/FR-2242` (its `du` and `git count-objects`) at
most once per `LAGRANGE_SEATDISK_SECONDS` (default 3600). It SHALL keep each `seat` line it measured, with the time it
measured it and the seat's path, in `DIR/.seatdisk-ACCOUNT.cache` under its run directory, written whole, and SHALL
reprint the kept line in `seatdisk-ACCOUNT.txt` while it is younger than that bound. An `unread` line SHALL NOT be kept,
so the next run measures that seat again. A seat that is gone SHALL drop out of both files. The lines of
`seatdisk-ACCOUNT.txt` SHALL keep the format of `coding-loop/FR-2242`.

#### Scenario: a second run within the hour reprints the seat line {#coding-loop/FR-2633/S1}
- **GIVEN** an account home with `lane-gate/demo`, a git clone, and a `du` on `PATH` that logs each call
- **WHEN** `lagrange-health-units` runs, the clone gains a 50000-byte file, and it runs again
- **THEN** `du` was called once, and both runs wrote the same `seat` line for the clone

#### Scenario: a kept line past the bound is measured again {#coding-loop/FR-2633/S2}
- **GIVEN** the home of S1 and `LAGRANGE_SEATDISK_SECONDS=0`
- **WHEN** `lagrange-health-units` runs, the clone gains a 50000-byte file, and it runs again
- **THEN** `du` was called twice, and the second `seat` line's bytes are at least 50000 over the first's

### Requirement: `coding-loop/FR-12242` - gate runs that keep failing for one reason are one alert

A gate run whose build broke in a dependency or whose dependencies do not match the lock, with no test run, SHALL be class `harness` with cause `cold-build`. Each red `gate_run` event SHALL record its `first_error`, a `signature` of its cause and that error with paths, hex runs and digits replaced, and `outside`: true for class `harness`, and for any other class when its findings name no file the change touched. A dependency that did not compile SHALL be signed by the dependency's name.

The health pass (`coding-loop/FR-1616`) SHALL find `gate:repeat:REPO` when, since the repository's last green gate run and within 7 days, 3 finished reds in a row of at least 2 changes share one signature and lie outside. A run the gate capped before it started is not finished. The finding SHALL name the count, the signature, the first error, the changes and the seats, with the first run's log as its evidence. It SHALL be one alert item of `coding-loop/FR-1617`, stay open through later reds and close on the next green run.

#### Scenario: a build that broke before any step {#coding-loop/FR-12242/S1}
- **GIVEN** a gate log that ends in `Could not compile dependency :yamerl`, and one that ends in a lock mismatch, each recorded with every step as failing
- **WHEN** the run is classed
- **THEN** its class is `harness` and its cause is `cold-build`

#### Scenario: one broken dependency has one signature {#coding-loop/FR-12242/S2}
- **GIVEN** two logs of one broken dependency whose compiler names different files first, and a lock mismatch log
- **WHEN** their first errors are signed
- **THEN** the first two signatures are equal, the third differs, and the first error is the compiler's first line

#### Scenario: a lint red in the change's own file {#coding-loop/FR-12242/S3}
- **GIVEN** a `format` red whose finding names `lib/a.ex`
- **WHEN** it is signed for a change that touched `lib/a.ex`, and for one that touched only `lib/b.ex`
- **THEN** it lies outside only for the second

#### Scenario: three alike are one alert until a green run {#coding-loop/FR-12242/S4}
- **GIVEN** three reds in a row with one signature, two of change `a` and one of change `b`
- **WHEN** the health pass runs, runs again after a red with another signature, and again after a green run
- **THEN** one alert names the signature, the count, both changes, the first log and the seats, stays the one open alert, and is closed by the third pass

#### Scenario: fewer than three alike of two changes {#coding-loop/FR-12242/S5}
- **GIVEN** two reds alike; two alike with a capped run; three alike with a green run between; or three alike of one change
- **WHEN** the health pass runs
- **THEN** it finds no `gate:repeat:`

#### Scenario: lint reds count only outside their changes {#coding-loop/FR-12242/S6}
- **GIVEN** three `lint` reds of three changes with one signature, each in a file of its change, then three that lie outside
- **WHEN** the health pass runs after each three
- **THEN** only the second three are an alert

#### Scenario: from the gate log to the alert {#coding-loop/FR-12242/S7}
- **GIVEN** two changes whose every gate run prints the log of a broken dependency
- **WHEN** the loop runs both and the health pass runs
- **THEN** each change took one coder turn, its first, and one alert to the orchestrator names the first error and both changes

### Requirement: `coding-loop/FR-10176` - a start refused for a gone change ends its work at once

When a start is refused and a change it names is not in the base tree, the runner SHALL withdraw the change's waiting runs with the reason `its change no longer exists` and close its open items. The watch SHALL hold such a change with no retry time while it is absent from the commit it reads; a refusal of a change that exists keeps its backoff.

#### Scenario: a gone change's runs and items end and it is not retried {#coding-loop/FR-10176/S1}
- **GIVEN** waiting runs and open items of a change `gone` absent from the base and of a change `c` present
- **WHEN** a start of `gone` is refused, and the watch reads the same commit 30 days later
- **THEN** the run of `gone` is withdrawn and its item closed, `c`'s run and item stay, `gone` is held with no retry time, and a refused start of `c` is not held past its backoff

### Requirement: `coding-loop/FR-799` - a steer's effect runs outside any database transaction

`Lagrange.Loop.Steer` SHALL read a subject's `rev`, run the steer's effect
with no database connection checked out and no transaction open, and then
record the steer in one conditional update applied only while the row still
has the `rev` read (`coding-loop/FR-207`). An effect that runs longer than
the repo's checkout timeout SHALL NOT fail the steer. Of two steers that read
the same `rev`, exactly one SHALL be recorded and its effect kept; the other
SHALL be refused as `stale`, and its effect SHALL leave nothing on the base.

#### Scenario: an effect longer than the checkout timeout is recorded {#coding-loop/FR-799/S1}
- **GIVEN** the repo started with a 200 ms checkout timeout and a priority steer whose commit hook sleeps 1 s
- **WHEN** `Steer.priority/4` runs with the subject's current `rev`
- **THEN** it returns `{:ok, :applied, row}` with `rev` one higher, and the base carries the commit

#### Scenario: no connection is held while the effect runs {#coding-loop/FR-799/S2}
- **GIVEN** a repo pool of size 1 and a priority steer whose commit hook blocks until released
- **WHEN** another process reads the subject row while the hook blocks
- **THEN** that read returns within 1 s

#### Scenario: of two racing steers one is kept {#coding-loop/FR-799/S3}
- **GIVEN** two priority steers on different changes that both carry the same `rev`
- **WHEN** they run at once, 20 rounds
- **THEN** in each round exactly one returns `applied`, the other is refused as `stale`, and the base holds exactly one new commit

### Requirement: `coding-loop/FR-800` - the base's file is the truth for a priority steer

A priority steer whose record update fails or is refused after its commit
SHALL leave no commit on the base or on any ref, and SHALL name the failure.
Before it compares a command's `rev`, a priority steer SHALL compute the
order from the base's metadata and, when it differs from the row's value,
SHALL record the base's order at `rev + 1` with one `steer_reconciled` event
naming the old value, the new value and the base commit.

#### Scenario: a failed record leaves no commit {#coding-loop/FR-800/S1}
- **GIVEN** a priority steer whose record update raises a connection error
- **WHEN** it runs
- **THEN** it returns an error naming the database, the base's tip is unchanged, and no ref and no worktree holds the commit

#### Scenario: a row that disagrees with the base is reconciled {#coding-loop/FR-800/S2}
- **GIVEN** a row at `rev` 31 whose value lists `a 1`, and a base whose metadata gives `b 1` only
- **WHEN** a person runs `priority c 2` without `--rev`
- **THEN** one `steer_reconciled` event names `a 1` and `b 1`, the row ends at `rev` 33 with `b 1, c 2`, and the base carries `priority: 2` for `c`

#### Scenario: a reconciled subject refuses a command at the old rev {#coding-loop/FR-800/S3}
- **GIVEN** the row and base of S2
- **WHEN** the orchestrator runs `priority c 2 --rev 31`
- **THEN** it is refused as `stale` at `rev` 32, and the base is unchanged

### Requirement: `coding-loop/FR-801` - setting the value already on the base is already applied

When the base's metadata of a change already carries the priority a command
sets (or, for `none`, carries no `priority:` line), the command SHALL make no
commit and run no hook, SHALL answer `already applied` with the subject's
`rev`, and SHALL exit 0.

#### Scenario: a repeat of an applied priority runs no hook {#coding-loop/FR-801/S1}
- **GIVEN** a base whose change C has `priority: 1`, a row that agrees, and a commit hook that writes a marker file
- **WHEN** the orchestrator runs `priority C 1 --by orchestrator --rev R` with the current `rev`
- **THEN** it prints `C: priority 1 already applied, priority at rev R`, exits 0, the marker file does not exist, and the base's tip is unchanged

#### Scenario: none on a change without a priority is already applied {#coding-loop/FR-801/S2}
- **GIVEN** a base whose change C has no `priority:` line
- **WHEN** a person runs `priority C none`
- **THEN** it answers `already applied` and no commit is made

### Requirement: `coding-loop/FR-802` - a priority commit lands on the base the watch reads

`Lagrange.Loop.Priority.set/4` SHALL make its commit on the base that
`Gatehouse.Base.ref/1` names, in a temporary worktree of the base's tip,
whatever the checkout's `HEAD` is. After the steer is recorded, it SHALL
publish the commit to `origin` with a lease on the base's old tip, then move
the local base to it. A refused publish SHALL leave the local base where it
was and fail the command, naming the refusal. The temporary worktree SHALL
be removed in every case.

#### Scenario: a detached checkout does not strand a priority {#coding-loop/FR-802/S1}
- **GIVEN** a loop checkout whose `HEAD` is detached at an older commit, with a bare `origin`
- **WHEN** `priority C 1` is applied
- **THEN** `origin`'s base and the local base both carry `priority: 1` for C, the checkout's `HEAD` is unchanged, and the next `Watch.read/2` view lists C at priority 1

#### Scenario: a moved origin refuses the publish {#coding-loop/FR-802/S2}
- **GIVEN** an `origin` whose base moved after the local base was fetched
- **WHEN** `priority C 1` is applied
- **THEN** the command fails naming the refused push, the local base is unchanged, no temporary worktree remains, and the next steer reconciles the row (`coding-loop/FR-800`)

### Requirement: `coding-loop/FR-389` - the host prepush derives the gate records on the tree it proves

Before its first step, a host prepush SHALL drop every baseline and ceiling
row that no longer holds, and SHALL start no agent turn
(`coding-loop/FR-1972`). It SHALL prove the tree that results and record
the pass with the patch that took SHA to that tree. Importing the pass
SHALL commit the patch alone on SHA, so the new commit's tree is the proved
tree. A patch that touches a path other than a rehearsal record, a baseline
or a ceiling SHALL be refused at import, naming the path.

#### Scenario: the derived rows travel with the pass {#coding-loop/FR-389/S1}
- **GIVEN** a branch at SHA with a baseline row that no longer holds and three open loop changes whose `rehearsal.txt` names an older lib tree
- **WHEN** the host prepush runs for SHA and passes, and then `mix gatehouse.passed.import prepush SHA --patch` runs in the lane
- **THEN** no agent turn ran, the three records are unchanged, the lane holds one new commit touching only the baseline with a `Records-For:` trailer naming SHA, and the imported pass is for that commit

#### Scenario: a stale baseline row is dropped before the steps {#coding-loop/FR-389/S2}
- **GIVEN** a base whose `surface.baseline` lists an export that another package now calls
- **WHEN** the host prepush runs
- **THEN** `package_surface` passes, the records patch drops that one row, and no other row changes

#### Scenario: a patch outside the records is refused {#coding-loop/FR-389/S3}
- **GIVEN** a records patch that also changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`
- **WHEN** the pass is imported
- **THEN** the import exits non-zero naming `runner.ex`, and nothing is committed or imported

### Requirement: `coding-loop/FR-10400` - a task whose last stop waited on an unmet prerequisite gets no turn

Before the turns of a loop, the runner SHALL read each picked task's last `held` verdict in the store. When its hold is `after:ID`, `after:CHANGE ID` or `change:NAME` and is met neither at the loop's base nor on the head of the loop's branch, the runner SHALL skip the task with a `skipped` event naming the hold and the base, start no turn for it, and hold the later tasks of its change as a held run's wait holds them (`coding-loop/FR-1984`).

#### Scenario: an unmet change wait starts no turn until the change is archived on the base {#coding-loop/FR-10400/S1}
- **GIVEN** task 1.1 of change `c` whose last `held` verdict holds on `change:other-change`, and `other-change` open on the base
- **WHEN** the loop runs `c`, then again after `other-change` is archived on the base
- **THEN** the first loop sends no turn and records `skipped` naming `change:other-change`, and the second converges task 1.1

#### Scenario: a task wait met on the base runs at once {#coding-loop/FR-10400/S2}
- **GIVEN** task 1.1 of change `c` whose last `held` verdict holds on `after:other-change 1.1`, and a commit with `Change: other-change` and `Task: 1.1` on the base
- **WHEN** the loop runs `c`
- **THEN** task 1.1 gets its turn

### Requirement: `coding-loop/FR-10401` - a task whose own check already passes on the base is ticked from its output

A task that names scenario ids, each cited by a tracked `_test.exs` file of the checkout, and carries its record (`Fault-injection:` and `Caught-by:` lines, or `{no-behavior: R}`) SHALL run its `Verify:` commands as a `gate` task does (`coding-loop/FR-2158`) before any coder turn: green SHALL tick and commit the task with the commands' output in its closing note and no model turn; red SHALL start the coder turn with the failing command and its output. A task with an uncited scenario or no scenario SHALL run no command first.

#### Scenario: a cited scenario whose check passes is ticked with no turn {#coding-loop/FR-10401/S1}
- **GIVEN** task 1.1 naming a fixture scenario id with its record and `Verify: mix test test/a_test.exs`, and `test/a_test.exs` citing that id
- **WHEN** the loop runs and the command exits 0
- **THEN** no agent request is sent, the branch ticks 1.1, and the closing note carries the command's output

#### Scenario: an uncited scenario goes to the coder with no pre-run {#coding-loop/FR-10401/S2}
- **GIVEN** the same task with no tracked test citing its scenario id
- **WHEN** the loop runs
- **THEN** no command runs before the coder's turn

### Requirement: `coding-loop/FR-10402` - a canned stop is answered in its session

When a turn ends partial with a closing note that names no block, the runner SHALL, before it opens any ask, give the session the line `Lagrange.Loop.Settle` would answer the ask `blocked: task ID: REASON` with, record a `settled` event with its class and `in_session: true`, and open no inbox item. The answered stop SHALL be recorded as a stop, so a second stop with no edit holds as `coding-loop/FR-10295` says. A stop the settle pass would hold or escalate, or the same stop again in the session, SHALL park as before.

#### Scenario: a canned stop is answered in its session {#coding-loop/FR-10402/S1}
- **GIVEN** a turn that stops partial with "let the runner's check judge the tree", and one that stops with "I stopped here"
- **WHEN** the runner judges the turn
- **THEN** the next request resumes the same session with "this is not a blocker" or "name the block", one `settled` event has `in_session: true`, and the inbox is empty

#### Scenario: the same stop again parks with its ask {#coding-loop/FR-10402/S2}
- **GIVEN** a turn that stops with "let the runner's check judge the tree", and its answered turn that edits and stops with it again
- **WHEN** the runner judges the second turn
- **THEN** the run parks with the ask `blocked: task 1.1: let the runner's check judge the tree`

### Requirement: `coding-loop/FR-12295` - an open item ends with its reason

An open orchestrator item SHALL name something its addressee can still do. The watch SHALL keep at most one open item per change for each of these causes: its claim lapsed, a run of it ended, a branch of it is handed back unlanded; the item's text SHALL follow the newest cause. Each health pass SHALL close, in one update and with `closed_as` `cleared`, every undecided `run_ended` or lapsed-claim item whose change had a run that started, an answer or a landing after the item was last raised, whose change is archived, or that has a newer open item of its cause. The watch SHALL close a lapsed-claim item when the change is claimed again.

A loop with an outcome SHALL read as live while the process of its newest answer runs: the status SHALL show it with no outcome, a slot wait SHALL name it live, and its `failed` item SHALL close.

#### Scenario: an ended run's item closes once its change moved on {#coding-loop/FR-12295/S1}
- **GIVEN** an open `run_ended` and an open lapsed-claim item for each of five changes, of which one was run again, one answered, one landed and one archived since
- **WHEN** the health pass clears the inbox
- **THEN** only the two items of the fifth change stay open

#### Scenario: one cause has one open item {#coding-loop/FR-12295/S2}
- **GIVEN** four open `run_ended` items and four open lapsed-claim items of one change
- **WHEN** the health pass clears the inbox
- **THEN** the newest of each stays open

#### Scenario: a resumed loop reads as live {#coding-loop/FR-12295/S3}
- **GIVEN** a loop that ended `failed` with an open `failed` item, whose newest answer's process runs
- **WHEN** the status is read and the watch ticks
- **THEN** the loop shows no outcome and the item is closed

#### Scenario: a dead answer leaves the loop failed {#coding-loop/FR-12295/S4}
- **GIVEN** the loop of S3 whose answer's process is gone
- **WHEN** the status is read
- **THEN** the loop shows `failed`

#### Scenario: a slot wait names a resumed holder live {#coding-loop/FR-12295/S5}
- **GIVEN** a run that waits for a slot the loop of S3 holds, past the wait's bound
- **WHEN** the wait is raised
- **THEN** the item names the holder `(live)`

#### Scenario: the hand-backs of a change are one item {#coding-loop/FR-12295/S6}
- **GIVEN** two unlanded hand-back branches of one change, both older than 30 minutes
- **WHEN** the watch's hand-back step runs
- **THEN** one open `handback:CHANGE` item names both branches

#### Scenario: a claim made again closes its lapse {#coding-loop/FR-12295/S7}
- **GIVEN** an open lapsed-claim item for each of two changes
- **WHEN** one of them is claimed again
- **THEN** its item closes and the other's stays open

### Requirement: `coding-loop/FR-667` - a loop that cannot be placed ends as a recorded failure

When a loop's worktree cannot be created, prepared, or given its changes' branches, the runner SHALL record a `worktree_failed` event with the reason, SHALL finish the loop `failed` with an empty `worktree`, and SHALL record `loop_ended`. It SHALL NOT crash.

#### Scenario: a start from a gone branch or a failed prepare is a failed loop {#coding-loop/FR-667/S1}
- **GIVEN** a loop started `--from` a branch that no longer exists, or one whose worktree does not prepare
- **WHEN** the runner places it
- **THEN** the loop ends `failed`, its `worktree_failed` event names the reason, and `loop_ended` records `failed`

### Requirement: `coding-loop/FR-1872` - a coder task gets its context pack

The runner SHALL put in each coder task's prompt a context pack composed
from files only: the task's last red (its first line, at most 400 bytes)
when it has one; each path the task names or its change's `contract.yaml`
names for the task's scenarios, with the path's line count; the line span
of each module the task text names in that path, and the line of each
function it names as `name/arity`; for a test path, the line of each
scenario id the task names; and, when no skill carries the task, the
task's text and the scenario lines it names. A path absent from the tree
SHALL be listed as a new file. The pack SHALL name nothing the task and
its contract do not name.

#### Scenario: the pack names the task's files and spans {#coding-loop/FR-1872/S1}
- **GIVEN** a fixture task naming `lib/a.ex` with module `Fix.A` and function `run/2`, and a contract test holding scenario `fix/FR-1/S1`
- **WHEN** the pack of the task is built
- **THEN** it holds `lib/a.ex` with its line count, the span of `Fix.A`, the line of `run/2` and the test path with the line of `fix/FR-1/S1`, and no path the task does not name

#### Scenario: a missing path is a new file {#coding-loop/FR-1872/S2}
- **GIVEN** a task naming `lib/new.ex`, which the tree lacks
- **WHEN** the pack is built
- **THEN** the line of `lib/new.ex` says it is not in the tree and a new file

#### Scenario: text and red only when due {#coding-loop/FR-1872/S3}
- **GIVEN** a task with a last red of two lines
- **WHEN** the pack is built with `text: false`, then with `text: true`
- **THEN** both hold the red's first line only, the first holds no task text, and the second holds the task text and the scenario lines it names

#### Scenario: the first prompt carries the pack {#coding-loop/FR-1872/S4}
- **GIVEN** a prompt context with a pack
- **WHEN** `Prompt.first/1` and `Prompt.next/1` render it
- **THEN** each holds the pack once, after the task body, and a context without a pack renders as before

### Requirement: `coding-loop/FR-1873` - the pack is bounded by `pack_bytes`

The pack SHALL be at most `loop: [pack_bytes:]` bytes (default 6000), cut
at a line boundary, ending in a line that gives the cap and the count of
lines left out. `pack_bytes: 0` SHALL give no pack and a prompt equal to
the one without this requirement.

#### Scenario: a cut is counted {#coding-loop/FR-1873/S1}
- **GIVEN** a task naming ten paths and a cap that fits four of their lines
- **WHEN** the pack is built
- **THEN** it is within the cap, holds four path lines whole and ends with the cut line naming the cap and the lines left out

#### Scenario: zero turns it off {#coding-loop/FR-1873/S2}
- **GIVEN** `pack_bytes: 0`
- **WHEN** the pack is built
- **THEN** it is the empty string

#### Scenario: the default is 6000 {#coding-loop/FR-1873/S3}
- **GIVEN** the loop's default config
- **WHEN** `pack_bytes` is read
- **THEN** it is 6000

#### Scenario: the measure on the fixture {#coding-loop/FR-1873/S4}
- **GIVEN** a fixture task naming three files, one test and two scenarios
- **WHEN** the pack is built
- **THEN** each named path, module span and function line is in it, and its bytes are under 10 percent of the fixture change's `tasks.md` plus spec bytes

### Requirement: `coding-loop/FR-10180` - a failed delivery is retried with a backoff, then the orchestrator is alerted

The watch SHALL start a decided item's delivery again after a failed one: the first retry at once, and after n counted failures (n of 2 or more) no sooner than 60 s * 2^(n-2) after the newest. A failure the host caused (no free slot, a platform end) SHALL count towards no try. At the third counted failure the watch SHALL clear the decision, name the fault on the item and raise one `harness:delivery:RUN8` item addressed to the orchestrator, so no run waits behind a decided item that is not delivered.

#### Scenario: a delivery that keeps failing raises one harness item {#coding-loop/FR-10180/S1}
- **GIVEN** a run waiting on an ask whose answer is recorded
- **WHEN** its delivery fails twice, then a third time
- **THEN** it is due at once after the first failure, 60 s after the second, and the third leaves one `harness:delivery:` item for the orchestrator naming the three tries

### Requirement: `coding-loop/FR-10181` - an orphan the host caused spends no resume

When the watch records a loop orphaned by a run unit the host ended (`Crashes.unit_class/2` is `platform`: an OOM kill or a signal), the `orphaned` event SHALL carry `harness: true`, so the answer that resumes its run spends none of the run's `Reap.limit/0` resumes. The reap SHALL read the newest `orphaned` event of the loop.

#### Scenario: an OOM-killed unit is a harness stop {#coding-loop/FR-10181/S1}
- **GIVEN** two run units, one ended `oom-kill`, one ended `exit-code`
- **WHEN** the watch orphans their loops
- **THEN** the first `orphaned` event holds `harness: true` and the second `harness: false`

### Requirement: `coding-loop/FR-10182` - an escalation naming a harness cause never asks the person

A blocked note of kind `spec_contradiction` or `product_question` whose text, `on` or evidence names a slot, a seat, `deps`, a template or a compile step SHALL hold its run on `env:CAUSE` with `blocked_kind` `environment`, with no ask; the hold lifts on the next pass, which runs the task again. At `Blocked.env_limit/0` holds of one task the orchestrator SHALL get one `harness:CHANGE:TASK:CAUSE` alert. The kinds that protect a person (`data_loss`, `money`, `security`, `tenant_isolation`, `irreversible`) SHALL always ask.

#### Scenario: harness phrases hold, a harm or a product choice asks {#coding-loop/FR-10182/S1}
- **GIVEN** the notes "seat test template not building", "slot prepare must fetch lagrange 3bd1bf08 into slot deps" and "compile flags a missed alias", a `security` note naming deps and a product question on a currency
- **WHEN** the runner routes them
- **THEN** the first three hold on `env:seat`, `env:slot` and `env:compile` with no person item, and the last two ask

### Requirement: `coding-loop/FR-10183` - a missing mutation run warns and starts

A critical change whose `finish: [critical:]` names no `mix gatehouse.mutate` command SHALL start; the runner SHALL keep one open `notice` item `preflight:mutate:CHANGE` addressed to the orchestrator naming it.

#### Scenario: a critical change without a mutation run starts with a notice {#coding-loop/FR-10183/S1}
- **GIVEN** a critical change and `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** the loop starts it
- **THEN** the coder turn runs and one notice `preflight:mutate:c` names `finish: [critical:]` and `gatehouse.mutate`; with a mutate command there is no notice

### Requirement: `coding-loop/FR-10184` - admission counts the run slice's measured memory

While units run, the watch SHALL take no more turn and delivery slots than the running units plus the run slice's headroom (`MemoryMax` less `MemoryCurrent` of `lagrange-runs.slice`) over the larger of a running unit's mean use and the profile's `run_memory`, so a start waits instead of the kernel killing a run. A slice with no bound in bytes, or no running unit, SHALL bound nothing.

#### Scenario: a full slice takes no new turn {#coding-loop/FR-10184/S1}
- **GIVEN** a slice of 47 GiB holding 7 units
- **WHEN** they use 42 GiB, 21 GiB, or 7 GiB with a `run_memory` of 4 GiB
- **THEN** the slots are 7, 15 and 17

### Requirement: `coding-loop/FR-12294` - a loop command works in a checkout that moved past its build

On a loop host, a `mix lagrange.loop` command that runs in a checkout whose build is of another commit or another `mix.lock` SHALL run on the build there is, without Mix's dependency check. Every other command SHALL keep that check. While the base waits for the build of another `mix.lock`, no step of the watch SHALL move the checkout to it. The line that says an answer is queued for a slot SHALL first name why the run's last delivery failed, when that was not a want of slots.

#### Scenario: a loop command in a checkout past its build {#coding-loop/FR-12294/S1}
- **GIVEN** a checkout with a build stamped with its commit and lock, run on the host itself
- **WHEN** the commit or the lock moves and a person runs `mix lagrange.loop answer`, then `mix test`
- **THEN** the answer runs past the dependency check, and the test runs with it

#### Scenario: the checkout stays while its next build is made {#coding-loop/FR-12294/S2}
- **GIVEN** a landing of loop code that changes `mix.lock`, followed on `origin/green`
- **WHEN** the watch ticks while the build of the new lock is being made
- **THEN** the checkout stays at its commit

#### Scenario: a queued answer names why the last delivery failed {#coding-loop/FR-12294/S3}
- **GIVEN** a run whose last delivery failed for a reason that is not a want of slots, and every slot of the host taken
- **WHEN** a person answers the run
- **THEN** the line that says the answer is queued names that reason before the limit

### Requirement: `coding-loop/FR-378` - a rehearsal writes nothing into the host's loop database

A rehearsal SHALL run its scratch loop inside a sandbox of the loop's
database that is rolled back when the rehearsal ends, whether the scratch
loop converged, parked or raised, so that no loop, task run, event or inbox
item of the scratch repository remains in the database. The scratch
repository SHALL carry a marker file. Creating a loop, task run, event or
inbox item whose repository root holds that marker, or is a default scratch
path `lagrange-rehearsal-<n>/product`, SHALL be refused outside the sandbox,
naming the root.

#### Scenario: a converged rehearsal leaves no row {#coding-loop/FR-378/S1}
- **GIVEN** a checkout with `packages/lagrange_loop/lib` and a scripted coder that writes the fixture task
- **WHEN** the rehearsal of change `c` runs
- **THEN** it converges and writes `rehearsal.txt` with the scratch loop's status lines, and the database holds no row whose repository root is under the scratch directory

#### Scenario: a parked rehearsal leaves no waiting run {#coding-loop/FR-378/S2}
- **GIVEN** the same checkout and a scripted coder whose every turn ends blocked
- **WHEN** the rehearsal runs
- **THEN** it fails naming the outcome `waiting`, and the database holds no row under the scratch directory and no `waiting` task run

#### Scenario: a scratch root is refused outside the sandbox {#coding-loop/FR-378/S3}
- **GIVEN** the root `/tmp/lagrange-rehearsal-7/product`, and a directory holding the marker
- **WHEN** a loop and an event are created for each outside the sandbox, then a loop inside it
- **THEN** the first two are refused naming a rehearsal's scratch repository, the third is created and gone after the sandbox, and a loop of an ordinary root is created

### Requirement: `coding-loop/FR-379` - one command removes the rows rehearsals left

`mix lagrange.loop gc --rehearsals` SHALL remove every loop, task run, event
and inbox item whose repository root is a default scratch path
`lagrange-rehearsal-<n>/product` that no longer exists, SHALL keep the rows
of a scratch path that still exists and of every other root, and SHALL
print per kind the number of rows removed, or that there was none.
`--dry-run` SHALL print the same counts as "would remove" and remove
nothing.

#### Scenario: only gone scratch roots are removed {#coding-loop/FR-379/S1}
- **GIVEN** a loop, a waiting task run, an event and an item for each of a gone scratch path, an existing scratch path and an ordinary root
- **WHEN** `gc --rehearsals --dry-run`, then `gc --rehearsals` twice, run
- **THEN** the dry run removes nothing and prints "would remove 1 task_run rows of rehearsals", the first run removes the four rows of the gone path and prints "removed 1 loop rows of rehearsals", the other roots keep their four rows each, and the second run prints "no rehearsal rows to remove"

### Requirement: `coding-loop/FR-10187` - a red outside the task's diff is main's

A gate red whose findings all name files outside the task's diff against its
base SHALL be `outcome: red_main`, never `red_agent`. It SHALL spend none of the
run's retries or resumes and SHALL park as main's, of kind `red_main`; the loop
SHALL open one main repair and resume the run once main's static steps are
green again. `mix lagrange.upgrade` and the pin raise SHALL treat a precommit
red only in files the run did not touch as `red_main` and keep the raised pin.
A red with any finding that names no file stays `red_agent`.

#### Scenario: findings outside the diff {#coding-loop/FR-10187/S1}
- **GIVEN** a task whose diff is `mine.ex` and `new.ex`
- **WHEN** its precommit is red on `.gatehouse.exs` and `a.ex` alone
- **THEN** the outcome is `red_main`; a red that also names `mine.ex`, or a finding with no file, is `red_agent`

#### Scenario: the upgrade keeps the raised pin {#coding-loop/FR-10187/S2}
- **GIVEN** a pin upgrade whose precommit is red only on `lib/product.ex`, which the upgrade did not touch
- **WHEN** `mix lagrange.upgrade` runs
- **THEN** the upgrade's rewrites stay and nothing is restored

### Requirement: `coding-loop/FR-10188` - the watch judges each main tip with the static steps

After each landing on a product's main the watch SHALL run the static steps of
`gates/FR-1992` on the new tip, once per tip. A red tip SHALL open the main
repair at once, one per tip.

#### Scenario: one judgement per tip {#coding-loop/FR-10188/S1}
- **GIVEN** a main tip the static steps find red
- **WHEN** the watch ticks twice
- **THEN** the tip is judged once and the main repair holds its proof

### Requirement: `coding-loop/FR-10190` - a slot's deps files are the runner's to copy

The slot prepare SHALL replace each file under the slot's `deps/` that another
account owns with this account's copy, its contents, mode and times kept, and
SHALL log each file it could not replace.

#### Scenario: another account's deps file {#coding-loop/FR-10190/S1}
- **GIVEN** a slot whose `deps/` holds a file another account owns, and a `_build` file
- **WHEN** the slot is prepared
- **THEN** the deps file is this account's, with the same contents, mode and times, and the `_build` file is untouched

### Requirement: `coding-loop/FR-10191` - a build root's links resolve before each turn

Before each turn as a pool account, every link of the account's build root
`_build/as-USER` that resolves to nothing SHALL be pointed at what the
worktree's own link names, whether the root was copied by this turn, kept
from an earlier one or made by another tool.

#### Scenario: a kept root's dangling link {#coding-loop/FR-10191/S1}
- **GIVEN** a kept build root whose `priv` link `../../../../deps/app/priv` resolves to nothing
- **WHEN** a turn starts
- **THEN** the link reaches the worktree's `deps/app/priv`

### Requirement: `coding-loop/FR-10192` - a pool account's command shares what it writes

`lagrange-as` SHALL run every command with umask 002 and with git trusting
every repository, on both of its branches.

#### Scenario: umask and trust {#coding-loop/FR-10192/S1}
- **GIVEN** a caller with umask 022
- **WHEN** it runs a command through `lagrange-as`, with or without `-n`
- **THEN** the command sees umask 002 and `safe.directory` `*`

### Requirement: `coding-loop/FR-10193` - approve in a watch's root uses its own checkout

`approve` run in a watch's repository root whose base names a remote SHALL
fetch that remote, make the approval commit in a detached checkout of the
fetched base, push it as `coding-loop/FR-730` does, and remove the checkout,
leaving the root's `HEAD` and work tree as they were. With no such remote it
SHALL refuse as `coding-loop/FR-2768` does.

#### Scenario: approved from the watch's root {#coding-loop/FR-10193/S1}
- **GIVEN** a watch's root whose base is `origin/main`, and a draft awaiting approval
- **WHEN** the person runs `approve` there
- **THEN** `approve/<sha8>` on origin carries the approval, the root is unchanged and clean, no extra worktree is left, and the decision is recorded

### Requirement: `coding-loop/FR-10194` - status names a profile's slots that differ from its row

The loop_host role SHALL record the owner row's `slots` in the host profile
as `# inventory slots: N`. `status` SHALL print the profile's `slots` beside
that value when they differ.

#### Scenario: a drifted profile {#coding-loop/FR-10194/S1}
- **GIVEN** a host profile with `slots: 8` and `# inventory slots: 12`
- **WHEN** status is read
- **THEN** it names 8 in the profile and 12 in its inventory row

### Requirement: `coding-loop/FR-654` - setup proposes a product's slot preparation from its signs

`mix lagrange.loop setup` SHALL print the `loop: [prepare:]` a product's
signs call for when its `.gatehouse.exs` sets no `prepare:`. A project
with an `assets/` directory and an `assets.build` alias in its `mix.exs`
calls for `["assets.build"]` when it is the root, and for `["cmd",
"--app", APP, "mix", "assets.build"]` when it is the umbrella app `APP`
under `apps/`. Setup SHALL print nothing about `prepare:` when there are
no signs or when `.gatehouse.exs` sets `prepare:`, and SHALL NOT write
`.gatehouse.exs`.

#### Scenario: a root project with assets {#coding-loop/FR-654/S1}
- **GIVEN** a project with `assets/`, an `assets.build` alias in its `mix.exs` and no `prepare:` in `.gatehouse.exs`
- **WHEN** `mix lagrange.loop setup` reads its signs
- **THEN** it prints `prepare: [["assets.build"]]` and `.gatehouse.exs` is unchanged

#### Scenario: an umbrella app with assets {#coding-loop/FR-654/S2}
- **GIVEN** an umbrella whose `apps/web` has `assets/` and an `assets.build` alias, and whose `apps/core` has neither
- **WHEN** setup reads its signs
- **THEN** it proposes `[["cmd", "--app", "web", "mix", "assets.build"]]` only

#### Scenario: no signs, or a written prepare {#coding-loop/FR-654/S3}
- **GIVEN** a project with `assets/` and no `assets.build` alias, and a second project with both signs and `loop: [prepare: []]`
- **WHEN** setup reads the signs of each
- **THEN** it proposes nothing for either

### Requirement: `coding-loop/FR-10143` - a library diff takes the standard reviewer, carries its stat and is read

A change whose diff against its base adds or changes a library file (a
path with a `lib/` segment ending in `.ex`) SHALL NOT be reviewed on
`light_reviewer:`; it SHALL take the entry `coding-loop/FR-2157` picks for
its tiers, `standard_reviewer:` for `gate`, `mechanical` and `standard`
work. The light reviewer SHALL stay for a diff of docs, specs, tests or
configuration only. The reviewer's prompt SHALL carry the diff's stat
(`git diff --stat`) above the diff. A review turn that answers `pass` on
a diff of N library files after fewer than N `Read` calls SHALL be taken
as `unknown`, with a finding naming both counts, so the review is asked
once more in a fresh session.

#### Scenario: a library file takes the standard reviewer and the stat {#coding-loop/FR-10143/S1}
- **GIVEN** a change of one `mechanical` and one `gate` task, radius `coupled`, whose diff writes `lib/c1.ex`
- **WHEN** the change is reviewed
- **THEN** the review runs on opus at medium, not on the light reviewer, and its prompt holds `Files changed:` followed by the stat line of `lib/c1.ex`

#### Scenario: a pass read less than its library files is asked again {#coding-loop/FR-10143/S2}
- **GIVEN** a change whose diff writes `lib/c1.ex` and `lib/c2.ex`, and a reviewer whose first turn answers `pass` after one `Read` and whose second answers `pass` after ten
- **WHEN** the change is reviewed
- **THEN** the reviewer is asked twice and the recorded verdict is `pass`

### Requirement: `coding-loop/FR-10144` - the reviewer judges code quality

The reviewer SHALL judge, after spec conformance, the code quality of
each library file of the diff, read in full, by the `lagrange-reviewer`
skill's `references/code-quality.md`: work the database can do done in
Elixir (a read followed by an `Enum` filter, count, sum, group, sort or
take; a count by `length` of a read; a loop of single reads or writes)
where a filter, aggregate, calculation, bulk action, upsert, identity,
check constraint or database default fits; an unbounded read of a growing
table on a command or tick path, or a new filter without its index; code
an existing module, helper, Spark DSL section, extension or macro
provides, a near copy, dead code, a module that could lose half its
lines; a macro where a function fits. Each finding SHALL name the file,
the line and the smaller fix, and SHALL block when it raises the cost of
a hot path or adds a copy. Only formatting SHALL be left to the gates.
The loop's reviewer prompt SHALL ask for this pass and name the
reference. The skill's evals SHALL hold a diff that reads whole tables
and filters them in Elixir, which the reviewer blocks, and the same
figures read through filtered queries and database counts, which it
passes.

#### Scenario: the loop's reviewer prompt asks for the code quality pass {#coding-loop/FR-10144/S1}
- **WHEN** a change that writes `lib/c1.ex` is reviewed
- **THEN** the reviewer's prompt names `references/code-quality.md` and the database-first findings

### Requirement: `coding-loop/FR-10244` - the watch moves its runtime copy with the pin

When a watch runs a runtime copy of Lagrange (`LAGRANGE_PATH` naming
`<checkout>-<commit>`) and its checkout's `mix.lock` pins another `lagrange`
commit, the watch SHALL check out the pinned commit into
`<checkout>-<commit>` beside the running copy. It SHALL seed
`<checkout>-<commit>.build` from the running build root by reflink copy and
run `mix deps.get` and `mix compile` with both. It SHALL then rewrite the
`LAGRANGE_PATH` and `MIX_BUILD_ROOT` lines of the unit's drop-in
`60-<checkout>-runtime.conf`, keep its other lines, reload the user manager
and restart. It SHALL remove the copies and build roots other than the new
and the running ones. A failed step SHALL leave the drop-in as it was and
hold the tick with the `pin:` item. The commit such a watch runs SHALL be
its copy's, never the lock's.

#### Scenario: a moved pin gets its runtime copy {#coding-loop/FR-10244/S1}
- **GIVEN** a watch on the runtime copy `product-aaaaaaaaaa`, an older copy beside it and a drop-in with one other line
- **WHEN** the lock pins commit B
- **THEN** `product-<B>` holds B, its build root holds the running one's files, `deps.get` and `compile` ran with both, the drop-in names both and keeps its other line, the user manager was reloaded, and only the running and the new copy remain

#### Scenario: a failed compile leaves the unit {#coding-loop/FR-10244/S2}
- **GIVEN** the same watch
- **WHEN** `mix compile` of the new copy fails
- **THEN** the switch fails naming the compile, the drop-in is unchanged and the user manager is not reloaded

#### Scenario: the running commit is the copy's {#coding-loop/FR-10244/S3}
- **GIVEN** a watch whose `LAGRANGE_PATH` is a runtime copy at A and whose lock pins B
- **WHEN** the watch reads the commit it runs
- **THEN** it is A; a `LAGRANGE_PATH` of another name is no runtime copy

### Requirement: `coding-loop/FR-10245` - the running platform commit beside the pin

Each watch tick SHALL record one `runtime` event when the commit it runs, the
`lagrange` pin of its base or its settings changed since the last one.
`mix lagrange.loop status` (text and `--json`) and the orchestrator brief
SHALL show that commit beside the pin, and since when they are apart. While
they are apart for over 30 minutes one `runtime-lag` item SHALL ask the
orchestrator; it SHALL close once they meet.

#### Scenario: a long gap asks the orchestrator {#coding-loop/FR-10245/S1}
- **GIVEN** a watch running A whose base pins B
- **WHEN** it ticks, again 31 minutes later, then once it runs B
- **THEN** status and the brief show A beside B, the second tick opens one `runtime-lag` item for the orchestrator, and the third closes it

### Requirement: `coding-loop/FR-10246` - a changed runtime ends a refusal's backoff

A refusal recorded before the newest `runtime` event, a change of the
running code, the pin or the settings, SHALL hold no change and SHALL not
count toward the identical refusals in a row (`coding-loop/FR-312`).

#### Scenario: changed settings restart a held change {#coding-loop/FR-10246/S1}
- **GIVEN** a change refused twice with the same reason and held by its backoff
- **WHEN** the loop's settings change on the base
- **THEN** the next tick starts it

### Requirement: `coding-loop/FR-10315` - a runtime copy the upgrade can use, and a bump tried again

A runtime copy SHALL be a git checkout whose `origin` is the lock's URL and
whose local branches follow `origin`'s, so `mix lagrange.upgrade` under it
fetches a later ref and finds it on a branch. `mix lagrange.upgrade` run by
the pin bump SHALL build in the worktree's own build root, never the
watch's (`MIX_BUILD_ROOT`, `MIX_BUILD_PATH` unset). A failed pin bump of a
tag SHALL be tried again once an hour has passed since its last try, three
tries in all, replacing the single try of `coding-loop/FR-653`.

#### Scenario: a later tag is fetched into the copy {#coding-loop/FR-10315/S1}
- **GIVEN** a watch switched to a runtime copy of commit B
- **WHEN** the lock's repository tags a later commit on `main` and the copy fetches its `origin`
- **THEN** the copy holds the tag and a local branch contains it

#### Scenario: a failed tag is tried again {#coding-loop/FR-10315/S2}
- **GIVEN** a stable tag whose upgrade fails
- **WHEN** the watch ticks at once, after an hour, after two and after three
- **THEN** it skips the tag, tries it, tries it, and skips it for good, with one `pin-bump:` item

### Requirement: `coding-loop/FR-10316` - the running commit is the compiled one, and the first copy is made

The commit a watch runs SHALL be the `HEAD` of the framework checkout its
code was compiled from, recorded in the compiled code, never read from
`mix.lock` or a directory name; only code compiled outside git reads the
lock. A lock that pins no git `lagrange` SHALL be in step with any running
commit. A watch whose unit has the drop-in `60-<checkout>-runtime.conf` and
runs no runtime copy SHALL make the first one in `~/.local/share/lagrange`
at its next pin move, as it moves a running copy (`coding-loop/FR-10244`).

#### Scenario: the compiled commit, not the lock {#coding-loop/FR-10316/S1}
- **GIVEN** a watch with `LAGRANGE_PATH` of another shape whose lock pins B
- **WHEN** it reads the commit it runs
- **THEN** it is the commit its code was compiled from

#### Scenario: a declared unit gets its first copy {#coding-loop/FR-10316/S2}
- **GIVEN** a watch without `LAGRANGE_PATH`, first without and then with a `60-<checkout>-runtime.conf` drop-in
- **WHEN** its lock pins B
- **THEN** it runs no copy, then runs one, and its switch makes `~/.local/share/lagrange/<checkout>-<B>`

### Requirement: `coding-loop/FR-10317` - the drop-in of the unit the watch runs in, read back and owned by converge

The runtime switch and the code follow SHALL act on the unit the watch
runs in (`/proc/self/cgroup`), else on the checkout's unit. After the
reload the switch SHALL read the unit's effective `Environment` with
`systemctl --user show`; when it does not name the new copy and build root
it SHALL put the drop-in back, reload, and fail naming the value read. The
`loop_host` converge SHALL remove a `60-*` drop-in of a loop unit other than
`60-<checkout>-runtime.conf` and name every drop-in it does not declare,
without failing.

#### Scenario: the own unit's drop-in {#coding-loop/FR-10317/S1}
- **GIVEN** a watch in the unit `lagrange-seat-7`
- **WHEN** it switches its runtime
- **THEN** the drop-in is `lagrange-seat-7.service.d/60-<checkout>-runtime.conf`

#### Scenario: an overriding drop-in fails the switch {#coding-loop/FR-10317/S2}
- **GIVEN** a hand drop-in `99-hand.conf` setting `LAGRANGE_PATH=/elsewhere`
- **WHEN** the watch switches its runtime
- **THEN** the switch fails naming `LAGRANGE_PATH=/elsewhere` and the runtime drop-in is as it was

#### Scenario: converge owns the drop-ins {#coding-loop/FR-10317/S3}
- **GIVEN** a loop unit with the declared drop-ins, a stale `60-old-runtime.conf` and a hand `99-hand.conf`
- **WHEN** converge runs
- **THEN** the stale one is removed, the declared ones stay, and `99-hand.conf` is named

### Requirement: `coding-loop/FR-10318` - a failed restart is tried again

When the code follow moved the checkout to a head and the restart of the
watch's unit failed, each later tick SHALL restart it again while the
checkout stays at that head, keeping the `code-follow:` item until one
succeeds. The newest event of a kind SHALL be read sorted by time and
sequence with a limit of one.

#### Scenario: the next tick restarts {#coding-loop/FR-10318/S1}
- **GIVEN** a followed landing whose restart fails
- **WHEN** the watch ticks again and the restart succeeds
- **THEN** the unit is restarted, the item closes and the events read `restart_failed` then `restarted`

### Requirement: `coding-loop/FR-10319` - bounded git calls and runtime copies, and a migrated switch

A git call of the loop SHALL be killed after its bound, 120 seconds for a
network verb and 600 for any other unless the caller names one, and SHALL
fail with status 124 naming the bound. A runtime switch SHALL remove every
copy, build root and partial copy of the checkout but the running one, and
the new one when it succeeds, whether it succeeds or not. It SHALL apply
the new code's loop migrations (`mix lagrange.loop migrate`) before it
points the unit at that code.

#### Scenario: a hanging fetch {#coding-loop/FR-10319/S1}
- **GIVEN** a git that never returns
- **WHEN** the loop fetches with a bound of 1 second
- **THEN** the call fails with 124 within seconds, naming the bound

#### Scenario: a failed switch leaves no copy {#coding-loop/FR-10319/S2}
- **GIVEN** a watch on a runtime copy with an older copy beside it
- **WHEN** the compile of the new copy fails
- **THEN** only the running copy remains

#### Scenario: the switch migrates first {#coding-loop/FR-10319/S3}
- **GIVEN** a watch on a runtime copy
- **WHEN** it switches
- **THEN** `mix lagrange.loop migrate` ran with the new copy before the drop-in was written

### Requirement: `coding-loop/FR-153` - a lane's hand-back is a file its state writes, so a refused call loses nothing

Each lane SHALL have a report file `lagrange/handback.json` under its
worktree's own git directory (`git rev-parse --git-dir`), which no commit
holds and `git status` never lists. `mix gatehouse.lane.report [PATH]
[--json]` SHALL write that file and print it, computed from the lane's
state alone, needing nothing from the agent: the change and lane, the
branch, the head sha, the base ref and its sha, the commits over the base
(sha and subject), each modified and untracked path, each task of the
change ticked between the merge-base and the head with its verify step
and its `Fault-injection:` and `Caught-by:` lines, naming those missing
on a task that changed behaviour, the requirement and scenario ids the
lane's diff adds, the verdicts the verdict record (`testing/FR-1034`)
holds for the head's tree with each gate's status and first finding, or
`none`, and the notes. `mix gatehouse.lane.note KIND TEXT`, KIND one of
`decision`, `question`, `base-finding` or `blocker`, SHALL append a note
with its kind, text and time to the file, at once, from inside the lane
or with `--lane PATH`. `mix gatehouse.handback` SHALL write the report's
git, verdict and note fields on every exit, its own verdict included, and
keep the task and id fields with the head they were computed at.

#### Scenario: a lane that ended without a message {#coding-loop/FR-153/S1}
- **GIVEN** a lane with two commits, task 1.1 ticked with its `Fault-injection:` and `Caught-by:` lines, task 1.2 ticked without them, no hand-back run, and no notes
- **WHEN** `mix gatehouse.lane.report PATH --json` runs from the main checkout
- **THEN** the head equals `git -C PATH rev-parse HEAD`, both commits are listed, 1.1 is complete, 1.2 names both missing lines, the verdicts are `none`, and the notes are empty

#### Scenario: notes survive a refused call {#coding-loop/FR-153/S2}
- **GIVEN** a lane in which `mix gatehouse.lane.note question "Pin the count per machine? Recommended: yes"` and `mix gatehouse.lane.note decision "slots from totals (design D2)"` ran, and no later command ran
- **WHEN** `mix gatehouse.lane.report PATH` runs
- **THEN** it prints both notes with their kinds and times, in that order

#### Scenario: the hand-back writes it {#coding-loop/FR-153/S3}
- **GIVEN** a lane whose trial merge fails one whole-tree check
- **WHEN** `mix gatehouse.handback` runs in it
- **THEN** it exits non-zero and the report file holds the head, the hand-back verdict `failed` and the check's first finding

#### Scenario: outside git {#coding-loop/FR-153/S4}
- **GIVEN** a committed, clean lane with notes and a written report
- **WHEN** `git status --porcelain` runs in it, and then `mix gatehouse.handback`
- **THEN** the status is empty, and the hand-back does not refuse for uncommitted work

#### Scenario: ids and uncommitted work {#coding-loop/FR-153/S5}
- **GIVEN** a lane whose commits add `widgets/FR-7` with scenarios S1 and S2, and a modified tracked file `lib/a.ex`
- **WHEN** `mix gatehouse.lane.report PATH --json` runs
- **THEN** the ids list `widgets/FR-7`, `S1` and `S2`, and the modified paths list `lib/a.ex`

### Requirement: `coding-loop/FR-154` - the orchestrator reads a lane's report and never resumes a lane only to get one

The orchestrator skill's lane reference SHALL direct the orchestrator to
start each lane with `mix gatehouse.lane.new`, to read `mix
gatehouse.lane.report PATH` when a lane's agent ends, whether its final
message holds a hand-back or not, to resume a lane only to send it
findings or a task, never to ask for its report, and to remove a lane
with `mix gatehouse.lane.done` and never with `git worktree remove`
directly. The lane protocol skill SHALL direct a lane to run `mix
gatehouse.lane.note` for each decision, question, base finding and
blocker at the moment it arises, and SHALL say that the final message's
hand-back is a summary of the report, not its only copy.

#### Scenario: the orchestrator's lane reference {#coding-loop/FR-154/S1}
- **GIVEN** the shipped `lagrange-orchestrator/references/lanes.md` and `lagrange-reviewer/references/landing.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.new`, `mix gatehouse.lane.report` and `mix gatehouse.lane.done`, say a lane is not resumed to obtain a report, and hold no `git worktree add` or `git worktree remove` line

#### Scenario: the lane protocol {#coding-loop/FR-154/S2}
- **GIVEN** the shipped `lagrange-lane-protocol/SKILL.md` and `references/handback.md`
- **WHEN** a test reads them
- **THEN** they name `mix gatehouse.lane.note` with its four kinds, and the file stays under 200 lines with no Cyrillic

### Requirement: `coding-loop/FR-10149` - the runner's own mix children count as work

The watch SHALL count a VM whose argv runs `mix format`, `mix deps.get`,
`mix deps.compile`, `mix compile` or a gate task as work of the loop it runs
under, and SHALL NOT reap a silent loop while such a VM runs.

#### Scenario: a silent loop busy in its runner's mix child is left alone {#coding-loop/FR-10149/S1}
- **GIVEN** a live loop silent past its wait limit, with no agent process
- **WHEN** a VM under its unit runs `mix format`, `mix gatehouse.step`, `mix deps.get`, `mix deps.compile` or `mix compile`
- **THEN** the watch leaves the loop running and records no orphan

### Requirement: `coding-loop/FR-10150` - an answer's base merge brings deps to its lock

When an answered run merges its base into the slot, the runner SHALL bring
the slot's git deps to the merged `mix.lock` before the turn, as it does
before a first turn. A sync that cannot reach the lock SHALL hold the run on
`env:slot-deps` with no ask.

#### Scenario: the answer's turn sees deps at the merged lock {#coding-loop/FR-10150/S1}
- **GIVEN** a parked run whose slot holds a dep at `old`, and a base that raised the lock to `new`
- **WHEN** a person answers the run and the runner merges the base
- **THEN** the turn finds the dep at `new` and a `slot_deps_synced` event records the move to `new`

### Requirement: `coding-loop/FR-10151` - a turn as another account starts in a working build and host profile

The per-account build copy SHALL resolve each relative symbolic link to the
target the original link resolved to, and SHALL keep absolute links. A turn as
another account SHALL carry the loop's `LAGRANGE_LOOP_HOST` when the loop has
one, beside `GATEHOUSE_ACTOR=agent` and the platform's `safe.directory` trust.

#### Scenario: a relative link resolves in the copy {#coding-loop/FR-10151/S1}
- **GIVEN** a build tree with `lib/app/priv` linked relative to `apps/app/priv`, and an absolute link
- **WHEN** a turn as another account seeds its build root
- **THEN** the copy's relative link resolves to the same directory and the absolute link is unchanged

#### Scenario: the turn's env names the host profile and the actor {#coding-loop/FR-10151/S2}
- **GIVEN** a loop with a host profile path
- **WHEN** a turn runs as another account
- **THEN** its env holds `LAGRANGE_LOOP_HOST` with that path, `GATEHOUSE_ACTOR=agent` and `safe.directory` `*`

### Requirement: `coding-loop/FR-10152` - a turn that cannot start names its cause

An empty turn SHALL be classified by the cause its last error line names, from
a fixed set: sudo_refused, not_signed_in, git_ownership, disk_full, docker,
deps, build_lock, permission, missing_path, unknown, or no_error when there is
no error line. The cause SHALL appear in the harness fault, in the alert's key
`empty_turn:HOST:CAUSE` and reason, and in the run's ask.

#### Scenario: an empty turn opens an alert keyed by host and cause {#coding-loop/FR-10152/S1}
- **GIVEN** an agent that exits before its first message with a dependency error
- **WHEN** the turn ends empty twice
- **THEN** the harness fault and the alert carry cause `deps`, the alert key is `empty_turn:HOST:deps` and the run's ask names `cause deps`

#### Scenario: the cause follows the last error line {#coding-loop/FR-10152/S2}
- **GIVEN** the error lines of a refused sudo, a missing login, dubious ownership, a full disk, a missing docker socket, a dependency error, a build lock, a refused permission, a missing path, another error and none
- **WHEN** each is classified
- **THEN** each gets its cause from the fixed set

### Requirement: `coding-loop/FR-12292` - a unit has a variable only when its caller has a value of it

A transient unit the platform starts (a loop, an answer delivery, a queued heavy run) SHALL have a variable its caller passes on only when the caller holds a non-empty value of it; a name the caller does not hold, or holds empty, SHALL be left out of the `systemd-run` arguments. `Lagrange.Env` SHALL read an empty variable as unset.

#### Scenario: an unset or empty variable is absent in the unit {#coding-loop/FR-12292/S1}
- **GIVEN** a watch with no `LAGRANGE_PATH` and no `MIX_BUILD_ROOT`, or with both empty, and a user manager that sets a bare name its caller lacks to the empty text
- **WHEN** the watch starts a delivery's unit
- **THEN** the unit has neither variable, has no empty variable, and has the watch's `PATH`

### Requirement: `coding-loop/FR-12293` - runs that die in boot on one cause are one critical item and cost one probe a tick

When two or more runs of one repository failed in phase `boot` since the last run that got past it, with the same last lines up to ids and numbers, the watch SHALL keep one critical item for the orchestrator at the tick that finds them, naming their count, those lines and the newest one's unit. While they stand it SHALL start at most one run per tick, and none while a run is still in `boot`; each change it holds back SHALL be named as waiting for that reason. The item SHALL close at the first tick after a run got past `boot`.

#### Scenario: two deaths on one cause are one item and one probe {#coding-loop/FR-12293/S1}
- **GIVEN** a repository with three approved changes and two runs that failed in `boot` with the same last lines but for an id and a number
- **WHEN** the watch ticks, ticks again while the probe is in `boot`, and ticks once more after the probe got past it
- **THEN** the first tick opens one critical item with the count, the lines and the unit and starts one run, the second starts none and opens no other item, and the third closes the item and starts the other two changes

#### Scenario: deaths on different causes hold nothing {#coding-loop/FR-12293/S2}
- **GIVEN** two runs that failed in `boot` with different last lines
- **WHEN** the watch ticks
- **THEN** it opens no item and starts every change it would have started

### Requirement: `coding-loop/FR-453` - a model call weighs its tokens by their price share

A model call's weighted tokens SHALL be its input, cache-creation,
cache-read and output tokens, each times its weight in `loop: [budget:
[weights:]]` (default `input: 1.0, cache_creation: 1.25, cache_read:
0.1, output: 5.0`, the weights of `coding-loop/FR-060`), summed and
rounded to an integer. Each coder and reviewer `turn` event SHALL record
`weighted`, the sum over the turn's calls, beside the four counts, and
each `closed` event the sum over the task's turns. A figure that reads
a `turn` event without `weighted` SHALL weigh its four counts with the
default weights. The per-call wall at `session_tokens` SHALL read a
call's context, its input, cache-creation and cache-read tokens,
unweighted.

#### Scenario: one call weighted {#coding-loop/FR-453/S1}
- **GIVEN** default weights and a fake agent whose one call reports 1000 input, 2000 cache-creation, 100000 cache-read and 3000 output tokens, and a closing note
- **WHEN** a coder turn runs
- **THEN** its `turn` event holds the four counts and `weighted` 28500, and the task's `closed` event holds `weighted` 28500

#### Scenario: weights from the config {#coding-loop/FR-453/S2}
- **GIVEN** `budget: [weights: [input: 1.0, cache_creation: 2.0, cache_read: 0.05, output: 5.0]]` and the call of S1
- **WHEN** a coder turn runs
- **THEN** its `turn` event holds `weighted` 25000

#### Scenario: the context wall reads the context unweighted {#coding-loop/FR-453/S3}
- **GIVEN** default settings, `repairs: 0`, and a fake agent whose first call reports 2 input, 20000 cache-creation and 0 cache-read tokens and whose second call reports 2 input, 1000 cache-creation and 229000 cache-read tokens
- **WHEN** a coder turn runs
- **THEN** the turn halts at its second call and its overflow event has kind `hard`, though the call weighs 24152

### Requirement: `coding-loop/FR-2228` - the loop unit runs the toolchain's mix

The unit `mix lagrange.loop setup` writes (`coding-loop/FR-141`) SHALL run the `mix` of the `bin` directory of the
Elixir that runs `setup`, never a `mix` found on `PATH`. The unit's `PATH` SHALL be the caller's with that directory
appended when missing. With no executable `mix` and `elixir` in that directory, `setup` SHALL fail naming it and SHALL
write no unit. On converge, the loop_host role SHALL remove the drop-in `30-real-mix.conf` of the loop unit when the
unit's `ExecStart` names a `mix` with an executable `elixir` beside it, and SHALL restart the running unit.

#### Scenario: a wrapper first on PATH is not the unit's mix {#coding-loop/FR-2228/S1}
- **GIVEN** a `PATH` whose first `mix` is a loop host's `lagrange-mix` and whose second is an Elixir install's
- **WHEN** `setup` writes a systemd unit
- **THEN** its `ExecStart` is the running Elixir's `bin/mix lagrange.loop watch`, and its `PATH` keeps the wrapper's directory first and holds that `bin` directory

#### Scenario: no toolchain mix, no unit {#coding-loop/FR-2228/S2}
- **GIVEN** an Elixir whose `bin` directory holds no `mix`
- **WHEN** the unit is written
- **THEN** it fails naming that directory, and no file is written

#### Scenario: the stand-in drop-in goes once the unit is right {#coding-loop/FR-2228/S3}
- **GIVEN** a running loop unit with the drop-in `30-real-mix.conf`
- **WHEN** a converge reads a unit whose `mix` has `elixir` beside it, then one whose `mix` has not
- **THEN** the first converge removes the drop-in and restarts the unit once; the second keeps the drop-in and restarts nothing

### Requirement: `coding-loop/FR-2229` - a landing with --wait waits out the host

An attached `lagrange-lane-gate REPO GATE --wait` claim of class `land` or `main` refused for the host, a refusal line
ending `the host is busy` (CPU pressure or free memory of `deployment/FR-1586`, the idle floor, the cost), SHALL wait
as a landing refused for seats waits: it SHALL print `REFUSAL; place P, this landing check waits for the host`, P the
number of landings waiting, every lane claim but one that `deployment/FR-12315` lets start SHALL meanwhile be refused with `a landing check waits for the next free
seat and goes first` (`coding-loop/FR-1970`), and it SHALL take a seat once no refusal holds. While the refusal is for
the host after `LANE_GATE_LOAD_WAIT_S` seconds (default 7200) from the start of its wait, it SHALL exit 75 with
`waited S s for the host; REFUSAL` and start no unit. A claim without `--wait` or of class `lane` SHALL keep the
refusal of `deployment/FR-1586`.

#### Scenario: a train landing waits out the pressure {#coding-loop/FR-2229/S1}
- **GIVEN** a pressure file whose `some avg60` is 20.37 and a bound of 20
- **WHEN** `precommit --class land --urgent --wait` arrives, a lane `precommit` arrives while it waits, and then `some avg60` falls to 12.00
- **THEN** the landing prints `place 1, this landing check waits for the host`, the lane claim exits 75 with `a landing check waits for the next free seat and goes first`, and the landing runs and exits 0

#### Scenario: the wait is bounded {#coding-loop/FR-2229/S2}
- **GIVEN** the host of S1 with `LANE_GATE_LOAD_WAIT_S=2` and a pressure that stays
- **WHEN** the landing arrives
- **THEN** it exits 75 with `waited 2 s for the host; cpu pressure 20.37 at or over the bound 20 (some avg60); the host is busy`, starts nothing and leaves no waiting mark

#### Scenario: without --wait, or as a lane, the refusal stands {#coding-loop/FR-2229/S3}
- **GIVEN** the host of S1
- **WHEN** `precommit --class land --urgent` and `precommit --wait` arrive
- **THEN** each exits 75 at once with the pressure line

### Requirement: `coding-loop/FR-2236` - every unit the watch starts runs the watch's mix

Each transient unit the watch starts, a loop's run unit (`coding-loop/FR-262`, `coding-loop/FR-662`), an answer's
delivery unit (`coding-loop/FR-1976`) and the lander's unit (`coding-loop/FR-598`), SHALL run, as its command and as its
`ExecStopPost` reap, the `mix` of the `bin` directory of the Elixir that runs the watch, as `coding-loop/FR-2228` takes
it, never a `mix` found on `PATH`. The unit's `PATH` SHALL stay the watch's, so the commands the loop starts still reach a
loop host's `lagrange-mix` first. With no executable `mix` and `elixir` in that directory, the watch SHALL start no unit
and SHALL record the start as failed, naming the directory. The `mix deps.get` the watch runs on a moved pin or
`mix.lock` (`coding-loop/FR-319`, `coding-loop/FR-569`, `coding-loop/FR-1940`) and a run runs on a moved base
(`coding-loop/FR-1504`) SHALL run that same `mix`, so it fetches into the checkout's own `deps/`, which the restarted
watch's toolchain mix checks at boot; with no such `mix` it SHALL fail naming the directory.

#### Scenario: a wrapper first on PATH is not the mix a run unit runs {#coding-loop/FR-2236/S1}
- **GIVEN** a `PATH` whose first `mix` is a wrapper that exits 1, and a toolchain `bin` holding `mix` and `elixir`
- **WHEN** the watch starts a loop in a unit
- **THEN** the unit's command and its reap are the toolchain's `bin/mix lagrange.loop`, the loop runs, and the wrapper is never called

#### Scenario: no toolchain mix, no unit {#coding-loop/FR-2236/S2}
- **GIVEN** the `PATH` of S1 and a toolchain `bin` without `mix`
- **WHEN** the watch starts a loop
- **THEN** no `systemd-run` is called, the wrapper is never called, and the loop records one `crashed` event naming that directory

#### Scenario: a moved pin fetches with the toolchain mix {#coding-loop/FR-2236/S3}
- **GIVEN** a checkout and a toolchain `bin` holding a `mix` that records its directory and arguments, and `elixir`
- **WHEN** the watch runs `mix deps.get` for a moved pin, and again with a toolchain `bin` without `mix`
- **THEN** the toolchain's `mix` ran `deps.get` once in the checkout, and without it the fetch fails naming that directory

### Requirement: `coding-loop/FR-1948` - a running loop keeps the code it started with

At its start a loop run SHALL load its own code: every module of the loop's
application and of the applications it depends on, and each module that the
product's `.gatehouse.exs` or the environment of those applications names,
with the modules that one calls by name. It SHALL NOT load the other modules
of the product's build then. A loop run SHALL NOT load a module of its own
code compiled after it started, and a run whose checkout moved under it SHALL
stop at its next safe point with the restart exit rather than fail inside a
landing.

#### Scenario: the checkout is rebuilt under a live run {#coding-loop/FR-1948/S1}
- **WHEN** a run is alive and its checkout is moved and recompiled, adding a module the run's next step calls
- **THEN** the run's next step either runs the code it started with or the run exits with the restart code before the step, and no `UndefinedFunctionError` occurs

#### Scenario: a module that no run calls stays on disk {#coding-loop/FR-1948/S2}
- **GIVEN** a build that holds the loop's applications and one more application, which no configuration names
- **WHEN** a run starts
- **THEN** every module of the loop's application is loaded, and no module of the other application is

### Requirement: `coding-loop/FR-790` - an answer keeps the run's uncommitted files and names them

When `mix lagrange.loop answer RUN TEXT` finds uncommitted or untracked files
in the run's worktree, it SHALL NOT refuse for them. Before it switches the
branch and restores the kept diff (`coding-loop/FR-005`), it SHALL save the
worktree's whole tree as a commit on its HEAD under
`refs/loop/RUN8/TASK-uncommitted` and clean the worktree. After the restore
it SHALL apply the saved commit on top, uncommitted. The answer's output and
its `worktree_restored` event SHALL name each saved file and the ref. A saved
file that conflicts with the kept diff SHALL go to the answer's turn as a
conflict (`coding-loop/FR-382`) whose text names the file and the ref, and
the worktree SHALL hold no conflict markers outside that turn. When the
saved tree equals the kept diff's tree, the answer SHALL skip the restore and
print that the kept diff was already on the worktree. No file SHALL be
discarded. `loop: [answer_keeps_uncommitted: false]` SHALL keep today's
refusal.

#### Scenario: an uncommitted tasks.md edit survives the answer {#coding-loop/FR-790/S1}
- **GIVEN** a parked run whose kept ref changes `lib/a.ex` and whose worktree holds an uncommitted edit of `openspec/changes/C/tasks.md`
- **WHEN** a person runs `answer RUN "go on"`
- **THEN** the answer resumes the coder, the worktree holds both the `lib/a.ex` change and the `tasks.md` edit, uncommitted, and the output names `openspec/changes/C/tasks.md` and `refs/loop/RUN8/TASK-uncommitted`

#### Scenario: a conflicting file goes to the turn {#coding-loop/FR-790/S2}
- **GIVEN** a parked run whose kept ref changes line 3 of `lib/a.ex` and whose worktree holds an uncommitted, different edit of the same line
- **WHEN** a person answers
- **THEN** the coder's turn receives a conflict naming `lib/a.ex` and the saved ref, the ref holds the uncommitted edit, and the answer exits 0

#### Scenario: a restore that already happened is not repeated {#coding-loop/FR-790/S3}
- **GIVEN** a parked run whose worktree already holds exactly its kept diff, uncommitted, after an answer that failed later
- **WHEN** a person answers again
- **THEN** the answer prints that the kept diff was already on the worktree, runs no cherry-pick, and resumes the coder

#### Scenario: the switch keeps today's refusal {#coding-loop/FR-790/S4}
- **GIVEN** the run of S1 and `loop: [answer_keeps_uncommitted: false]`
- **WHEN** a person answers
- **THEN** the answer ends with `uncommitted changes in openspec/changes/C/tasks.md` and the run still waits, as today

### Requirement: `coding-loop/FR-10195` - a machine fault is retried, then alerted, never asked

The settle pass SHALL read an ask naming a machine fault (EPERM or "not owner", ENOSPC, a missing command, a seat template failure, a docker daemon or test database the host routes to a seat; `Blocked.env_fault/1`) as the class `environment`, before any other class of its text: it SHALL withdraw the run so the watch starts the task again on a fresh slot while the task has fewer than `Blocked.env_limit/0` such retries, and then open one alert addressed to the orchestrator. It SHALL NOT escalate it to the person. A coder's escalation naming a machine fault SHALL hold on `env:CAUSE` as `coding-loop/FR-10182` holds a harness cause.

#### Scenario: a "not owner" copy is retried, then alerted {#coding-loop/FR-10195/S1}
- **GIVEN** a run asking "cp deps/ash/priv/x: EPERM (not owner); the deps owner must fix it" and one naming ENOSPC
- **WHEN** the settle pass runs, and the first task parks on the same ask after each retry
- **THEN** each is retried, the fourth ask of the task opens one orchestrator alert, and no item is addressed to the person

#### Scenario: a missing docker daemon or test database is the machine's {#coding-loop/FR-10195/S2}
- **GIVEN** the asks of 178 on 2026-12-20 naming a seat account's rootless docker daemon, "docker daemon for user dev3bel" and "a docker or PostgreSQL test host"
- **WHEN** the settle pass reads each, and a coder's `product_question` names one
- **THEN** each is the machine fault `test_db`, settled as `environment`, and the escalation holds on `env:test_db`

### Requirement: `coding-loop/FR-10196` - the runner's deps sync shares what it writes

After the deps sync of `coding-loop/FR-2241` moved a dependency in a slot of a set-group-ID pool directory, the runner SHALL share the slot with the pool group (`deployment/FR-525`), so a turn run as a pool user can write the files the sync wrote.

#### Scenario: a fetched dependency is group-writable {#coding-loop/FR-10196/S1}
- **GIVEN** a slot in a pool directory of mode 2775 whose `deps/dep` is off its lock
- **WHEN** the sync's fetch leaves a file of mode 0644
- **THEN** the file has the pool's group and group read and write

### Requirement: `coding-loop/FR-10197` - an ask that waits on the machine stays the machine's

An ask that waits on the machine, a usage limit refusal (`coding-loop/FR-013`) or a machine fault (`coding-loop/FR-10195`), SHALL be settled by the runner and MAY be answered by the orchestrator even when its item is escalated to the person. Any other item addressed to the person SHALL stay refused to the orchestrator (`coding-loop/FR-054`).

#### Scenario: an escalated machine fault is answered and retried {#coding-loop/FR-10197/S1}
- **GIVEN** a machine-fault ask and a product question, each escalated to the person
- **WHEN** the orchestrator answers both and the settle pass runs
- **THEN** the machine-fault answer is recorded and its next run retried, and the product question's answer is refused as addressed to the person

#### Scenario: an escalated limit ask is retried once a probe is accepted {#coding-loop/FR-10197/S2}
- **GIVEN** a run parked on a limit refusal whose item is escalated to the person
- **WHEN** the settle pass runs and a probe session is accepted
- **THEN** the run is retried

### Requirement: `coding-loop/FR-10198` - an orphan alert closes with its cause

Each watch tick SHALL close every open `harness:CHANGE:TASK:orphaned` alert whose run is no longer among the runs `Reap.orphan_asks/1` alerts on: withdrawn, answered, ended, or its task ticked.

#### Scenario: a withdrawn run's orphan alert closes {#coding-loop/FR-10198/S1}
- **GIVEN** a run resumed `Reap.limit/0` times, whose orphan alert is open
- **WHEN** the run is withdrawn and the watch ticks
- **THEN** the alert is closed

### Requirement: `coding-loop/FR-10308` - a landing carries its pass, and a push refused for a missing pass is requeued

When the lander's merge M has the tree its grade passed, it SHALL record M and
that tree as a `precommit` pass in the base checkout's ledger before any push.
A land grade that is the harness's (`coding-loop/FR-10177`) SHALL requeue the
change; a red one stays the change's repair. A landing push refused only
because the pushed commit has no recorded pass, or one killed at its time
limit with the remote's base unmoved, SHALL requeue the change with
the watch's backoff and one `harness:` item, and SHALL record no
`finish_parked`. On each tick the watch SHALL requeue, once per change, a
finish parked on a landing failure whose reason names a missing recorded pass.

#### Scenario: the pass is recorded before the push {#coding-loop/FR-10308/S1}
- **GIVEN** a trunk pre-push that refuses a head with no `precommit` row in the pushing checkout's ledger
- **WHEN** a change lands with a push
- **THEN** the push goes through and `precommit` has a recorded pass on M

#### Scenario: a harness land grade {#coding-loop/FR-10308/S2}
- **GIVEN** a land grade that exits 75 naming no step and no finding
- **WHEN** the change lands
- **THEN** the landing ends as a harness verdict and the base is unchanged

#### Scenario: a push refused for a missing pass {#coding-loop/FR-10308/S3}
- **GIVEN** a trunk pre-push that refuses every head with "precommit has no recorded pass on SHA"
- **WHEN** a finished change lands
- **THEN** the loop waits with one `finish_requeued` marked `landing: no_pass` and no `finish_parked`

#### Scenario: a push killed at its time limit {#coding-loop/FR-10308/S5}
- **GIVEN** a landing push whose git call is killed at its time limit, origin's base unmoved
- **WHEN** a finished change lands
- **THEN** the loop waits with one `finish_requeued` marked `landing: push_timeout` and no `finish_parked`

#### Scenario: an old park is requeued once {#coding-loop/FR-10308/S4}
- **GIVEN** an open `finish:C:land:OLD` question "the landing failed: ... has no recorded pass ..." of a parked loop
- **WHEN** the watch ticks, the change parks the same way again, and the watch sweeps again
- **THEN** the first question is closed and the change requeued and started after the backoff; the second stays open

### Requirement: `coding-loop/FR-2145` - a task commit of the runner runs no full gate

The runner SHALL commit a task on a lane branch so that the commit runs only the guards (`testing/FR-2064`) and no full precommit, and SHALL take as the task's check the task's own Verify tests, run on the task commit, plus the guards. A red Verify SHALL go back to the coder as a repair, as a red gate does today.

#### Scenario: a task commit starts no full gate {#coding-loop/FR-2145/S1}
- **GIVEN** a run with a task whose Verify tests pass
- **WHEN** the runner commits the task
- **THEN** no `mix gatehouse.run precommit` ran for that commit and the task is ticked

#### Scenario: a red Verify is repaired {#coding-loop/FR-2145/S2}
- **GIVEN** a task whose Verify tests fail on its commit
- **WHEN** the runner checks the task
- **THEN** the coder gets a repair turn carrying the failing output

### Requirement: `coding-loop/FR-2146` - one full precommit at the end of a run or batch

At the end of a run, or of a batch of `batch_tasks` tasks, the runner SHALL run one full precommit on the branch head, send every finding to the coder in one fix turn, and run the gate again until it is green or the `repairs`, `finish_repairs` and park limits stop it, as the finish gate does today.

#### Scenario: one gate at the end {#coding-loop/FR-2146/S1}
- **GIVEN** a run of three tasks, each committed with a green Verify
- **WHEN** the run ends
- **THEN** one full precommit ran on the head

#### Scenario: all findings in one turn {#coding-loop/FR-2146/S2}
- **GIVEN** the end gate of S1 red with findings in two steps
- **WHEN** the runner sends them
- **THEN** one fix turn holds the findings of both steps, and the gate runs again on its commit

### Requirement: `coding-loop/FR-2147` - landing still needs a green head verdict

A landing SHALL still require a recorded green precommit verdict on the branch head; a run whose end gate is not green SHALL NOT be handed to the land queue.

#### Scenario: no green head, no hand-off {#coding-loop/FR-2147/S1}
- **GIVEN** a run whose end gate stayed red at the repair limit
- **WHEN** the runner ends it
- **THEN** it parks and queues nothing for landing

### Requirement: `coding-loop/FR-12302` - a gate's wait for a check seat is recorded

When a gate of a loop finds no free check seat and waits, the runner SHALL record one `seat_wait` event of the loop with the reason of the refusal, the place in the queue where the lane gate gave one, and the task. When a seat takes the gate, when it runs on its own host or when it ends without one, the runner SHALL record one `seat_taken` event with the seconds waited, the last reason, and the seat, `local` or none. A gate that did not wait SHALL record neither.

#### Scenario: a wait has its two events {#coding-loop/FR-12302/S1}
- **GIVEN** a loop whose gate is refused at place 3 and later takes seat 4
- **WHEN** the gate ends
- **THEN** the loop holds one `seat_wait` event with place 3 and the refusal, then one `seat_taken` event with the seconds, that reason and seat 4

#### Scenario: a wait without a seat is closed {#coding-loop/FR-12302/S2}
- **GIVEN** three gates: one waits until its command gives up, one waits and then runs on its own host, one takes a seat at once
- **WHEN** they end
- **THEN** the first wait ends with no seat, the second with `local`, and the third gate recorded no wait

### Requirement: `coding-loop/FR-12303` - a loop that waits for a check seat is named as waiting

While the newest of a live loop's `seat_wait`, `seat_taken` and `gate_run` events is a `seat_wait` of the last two hours, the loop SHALL be named as waiting for a check seat, with the minutes, its place when the wait began and the reason, wherever the loop would otherwise be named as silent, without output or as a cause of an idle host. It SHALL open no `silent` and no `no_output` item, and one `seat_wait` item for the orchestrator SHALL stand in place of the `silent` one until the wait ends. A run that waits for the host's load, for a turn or for the second run of a load-red gate, SHALL record a `turn_waiting` event of source `load`. The loops whose last event is such a wait, older than the silence bound, while a `load:` hold stands SHALL share one `load_wait` item for the orchestrator that names the runs and the host's figures, revised as they change, and SHALL open no `silent` item.

#### Scenario: the inbox names the wait {#coding-loop/FR-12303/S1}
- **GIVEN** a live loop whose last event is a `seat_wait` at place 3
- **WHEN** the watch ticks 61 minutes later, and again after a `seat_taken`
- **THEN** the first tick opens one `seat_wait` item that names 61 minutes, place 3 and the reason, and no `silent` item; the second leaves neither

#### Scenario: a waiting loop is no loop without output {#coding-loop/FR-12303/S2}
- **GIVEN** a window without a task commit in which one loop waited for a seat
- **WHEN** the watch looks for output, with that loop alone and then beside a loop that does not wait
- **THEN** the first look opens no `no_output` item, and the item of the second counts the other loop and names the wait

#### Scenario: an idle host names the wait {#coding-loop/FR-12303/S3}
- **GIVEN** an idle host with a live loop that waits for a check seat
- **WHEN** the health pass reads the waiting work
- **THEN** its finding names the loop's wait and the reason

#### Scenario: the vitals name the wait {#coding-loop/FR-12303/S4}
- **GIVEN** a loop past its median that waits for a check seat
- **WHEN** the vitals record it
- **THEN** its entry says that it waits for a check seat

#### Scenario: the runs that wait for the host's room share one item {#coding-loop/FR-12303/S5}
- **GIVEN** two live loops whose last event is a wait for the host's load, 62 minutes old, and a `load:` hold that reads `load 44 over 32 cores`
- **WHEN** the watch ticks, ticks again after one of them recorded a turn, and again once the hold is lifted
- **THEN** the first tick opens one `load_wait` item that names both runs and the figures, the second leaves it naming the other run alone, and the third closes it and names that run as silent

### Requirement: `coding-loop/FR-12304` - a bound counts work, not the wait for a seat

The time a loop's gates waited for a check seat SHALL not count to the wall bound of a delivery, and SHALL not end a run as one without a record. One wait SHALL count for at most two hours. A delivery SHALL end at twice its wall bound whatever it waited for.

#### Scenario: the seconds of the waits {#coding-loop/FR-12304/S1}
- **GIVEN** a loop with a closed wait, an open wait and a wait that began before the span
- **WHEN** the seconds waited in a span are read
- **THEN** each wait counts from its `seat_wait` to its `seat_taken` or to the end of the span, inside the span only

#### Scenario: a waiting run is not ended {#coding-loop/FR-12304/S2}
- **GIVEN** a live run past its turn bound without a record or an agent process, whose gate waits for a check seat
- **WHEN** the watch ticks
- **THEN** the run is left alone

#### Scenario: a delivery's waits are not its work {#coding-loop/FR-12304/S3}
- **GIVEN** a delivery whose gate waited 90 minutes for a seat
- **WHEN** the watch ticks past 180 minutes, and past 180 minutes of work
- **THEN** the first tick ends nothing and the second ends the delivery, naming the wall bound

### Requirement: `coding-loop/FR-12305` - a live fix run ends once main lost what it repairs

Before each coder turn of a fix run of a train review (`coding-loop/FR-12247`), the runner SHALL look for the line each of its findings names, as the reviewed commit holds it, in the base. When none of these lines stands in any file of the base, the runner SHALL keep the run's tree, close the run with one `settled` event of class `stale` and action `close` that names the places, and end the loop as stopped by the runner. A fix run that landed a task, or that has a finding without a line, SHALL go on.

#### Scenario: main lost what a live fix run repairs {#coding-loop/FR-12305/S1}
- **GIVEN** a fix run of two findings, and a landing on main that replaces both lines during its first turn
- **WHEN** its next task begins
- **THEN** no further turn starts, the run has one `settled` event of class `stale`, and the loop ended as stopped by the runner for that reason

#### Scenario: a fix run with something left goes on {#coding-loop/FR-12305/S2}
- **GIVEN** fix runs whose main still holds one of the lines, holds it in another file, never had a line named, or took a task of the run itself
- **WHEN** the runner asks whether they are stale
- **THEN** none is

### Requirement: `coding-loop/FR-10011` - work a branch already holds is not started again

`mix gatehouse.lane.new NAME --change CHANGE` SHALL, before it creates a branch, worktree or claim, refuse CHANGE when it
is carried, and `mix lagrange.loop run CHANGE` SHALL refuse it only when a hand-back branch carrying it can land
(`coding-loop/FR-10159`), and SHALL take up a landed commit carrying an open task (`coding-loop/FR-10158`) and a
hand-back that conflicts with `main` (`coding-loop/FR-10159`) instead of refusing. A change is carried: by a hand-back branch, a `lane/*` branch of `origin` whose
head `origin/main` does not hold, other than the branch the command would create, with a commit outside
`origin/main` naming CHANGE in its `Change:` trailer; or by a commit on `origin/main` that changes a path outside
`openspec/`, names CHANGE in its `Change:` trailer and names in a `Task:` trailer a task of CHANGE that `main`'s `tasks.md` leaves open, unless
`main`'s `tasks.md` names that commit in a `Progress: SHA` line (a part of an open task, not its whole). The refusal SHALL
name each branch with its head and `mix lagrange.ship BRANCH`, and each commit with its short sha, subject and task
ids. A ref that cannot be read SHALL be skipped.

#### Scenario: an unlanded hand-back carries the change {#coding-loop/FR-10011/S1}
- **GIVEN** a repository whose `origin` holds `lane/fix-1` with a commit carrying `Change: fix-it` that `main` lacks
- **WHEN** `mix gatehouse.lane.new again --change fix-it` runs, and the reader runs for `mix lagrange.loop run fix-it`
- **THEN** each refuses naming `lane/fix-1`, its head and `mix lagrange.ship lane/fix-1`, and no branch, worktree or claim exists

#### Scenario: a landed commit carries an open task {#coding-loop/FR-10011/S2}
- **GIVEN** `main` holds a commit changing `lib/a.ex` with `Change: fix-it` and `Task: 1.1`, and `fix-it`'s `tasks.md` on `main` leaves 1.1 open
- **WHEN** the reader runs for `fix-it`
- **THEN** it names that commit's short sha, its subject and task 1.1

#### Scenario: a commit tasks.md names as progress carries nothing {#coding-loop/FR-10011/S4}
- **GIVEN** `main` holds a commit changing `lib/a.ex` with `Change: fix-it` and `Task: 1.1`, and `fix-it`'s `tasks.md` on `main` leaves 1.1 open with a line `Progress: SHA` naming that commit
- **WHEN** the reader runs for `fix-it`
- **THEN** it names nothing and the command goes on

#### Scenario: nothing carries the change {#coding-loop/FR-10011/S3}
- **GIVEN** a hand-back of another change, a landed `lane/*` branch carrying `fix-it`, and a commit on `main` that only edits `openspec/changes/fix-it/`
- **WHEN** the reader runs for `fix-it`
- **THEN** it names nothing and the command goes on

### Requirement: `coding-loop/FR-10012` - every unlanded hand-back is listed and an old one alerts

`mix lagrange.loop status` SHALL print one line per hand-back branch of `coding-loop/FR-10011`, `handback BRANCH: SHORT,
AGE old, CHANGES`, its age counted from the committer time of its head, and `--json` SHALL hold the same under
`handbacks`. At each tick the watch SHALL keep one open `handback:BRANCH` alert item, for the orchestrator, for each
hand-back older than 30 minutes, announced once, and SHALL close it once the branch is held by `origin/main` or gone.
On a host whose profile names `lane_reports`, the watch SHALL count a branch `lane/NAME` for the alert only when
`NAME.report` there holds a `NAME-READY` or `NAME-DONE` line. The status line and the refusal of `coding-loop/FR-10011`
SHALL still name every unlanded branch.

#### Scenario: status lists a hand-back with its age {#coding-loop/FR-10012/S1}
- **GIVEN** `origin` holds `lane/fix-1`, unlanded, whose head was committed 45 minutes ago with `Change: fix-it`
- **WHEN** the status lines are built
- **THEN** one line names `handback lane/fix-1:`, its short head, `45 min old` and `fix-it`

#### Scenario: an old hand-back alerts until it lands {#coding-loop/FR-10012/S2}
- **GIVEN** the hand-back of S1, and `lane/new-1` committed 10 minutes ago
- **WHEN** the watch's hand-back step runs, then `lane/fix-1` is merged into `origin/main` and it runs again
- **THEN** the first run opens one `handback:lane/fix-1` item and none for `lane/new-1`, and the second closes it

#### Scenario: a branch without a hand-back in its lane's report alerts nobody {#coding-loop/FR-10012/S3}
- **GIVEN** `lane/base-1` and `lane/fix-1`, both unlanded for 45 minutes, and a report of `fix-1` with a `READY` line
- **WHEN** the watch's hand-back step runs
- **THEN** one item stands, for `lane/fix-1`

### Requirement: `coding-loop/FR-10013` - the orchestrator lands before it re-briefs

The `lagrange-orchestrator` skill SHALL tell the orchestrator, before it briefs any new fix lane, to list the unlanded
hand-backs (`mix lagrange.loop status`) and the landed commits for the symptom (`git log --grep`, the change's task
records), and to land or tick what it finds instead of re-briefing; and to land with `mix lagrange.ship`, which waits
on no heavy check (`coding-loop/FR-256`).

#### Scenario: the skill text says it {#coding-loop/FR-10013/S1}
- **GIVEN** the `lagrange-orchestrator` skill source
- **WHEN** it is read
- **THEN** it names `unlanded hand-backs`, `git log --grep` and `mix lagrange.ship` before any new fix lane

### Requirement: `coding-loop/FR-2061` - a cause the runner can check is a machine park addressed to the orchestrator

Before it parks a run on an ask addressed to the person, the runner SHALL check the run's slot and host for `deps_behind_lock`, `slot_owner`, `disk_floor` and `host_load`, in that order. When one fails, the ask SHALL carry that check's name as its `kind` and its evidence line, and SHALL be addressed to the orchestrator. When every check passes, or a check cannot run, the ask SHALL keep its addressee.

#### Scenario: a slot whose deps are behind its lock parks for the orchestrator {#coding-loop/FR-2061/S1}
- **GIVEN** a run whose coder records `missing_machine` and whose slot's `deps` were fetched for another `mix.lock`
- **WHEN** the runner parks the run
- **THEN** the ask's kind is `deps_behind_lock`, its addressee is the orchestrator, and its evidence names both lock hashes

#### Scenario: a slot of another account parks for the orchestrator {#coding-loop/FR-2061/S2}
- **GIVEN** a run whose coder records `needs_person` and whose slot's `_build` is owned by another account
- **WHEN** the runner parks the run
- **THEN** the ask's kind is `slot_owner` and its addressee is the orchestrator

#### Scenario: a person cause with a healthy machine stays the person's {#coding-loop/FR-2061/S3}
- **GIVEN** a run whose coder records `needs_person` and whose four checks pass
- **WHEN** the runner parks the run
- **THEN** the ask is addressed to the person with no machine kind

### Requirement: `coding-loop/FR-2062` - the steward retries a machine park once its check is green now

A steward `retry` entry that lists `deps_behind_lock`, `slot_owner`, `disk_floor` or `host_load` SHALL run that kind's check on the host the run's loop runs on now before it retries. While the check fails, the pass SHALL record one `waiting` row naming the kind and SHALL NOT retry or count a retry. When it passes, the steward SHALL retry as `coding-loop/FR-793` says, within the bounds of `coding-loop/FR-794`, and the runner SHALL rebuild the slot before the task starts when the kind is `deps_behind_lock` or `slot_owner`.

#### Scenario: a full disk waits, then retries once space is back {#coding-loop/FR-2062/S1}
- **GIVEN** a run parked with kind `disk_floor`, a `retry` entry listing it, and a disk under its floor
- **WHEN** a steward pass runs, the disk is freed, and a second pass runs
- **THEN** the first pass records `waiting: disk_floor` and no retry, and the second records one retry

#### Scenario: a load park retries on the host the loop moved to {#coding-loop/FR-2062/S2}
- **GIVEN** a run parked with kind `host_load` on host `a`, whose loop now runs on host `b` under its load bound
- **WHEN** a steward pass runs
- **THEN** the check reads host `b` and the run is retried

### Requirement: `coding-loop/FR-2134` - the health pass alerts on a host whose lane-gate stamp lags the host repository's pin

The health pass (`coding-loop/FR-1616`) SHALL read the lane-gate stamp of `deployment/FR-1603` of its own host from the
stamp file, and of each check host it gates on from the stamp the `lagrange-lane-gate` usage line names. It SHALL read
the pin from the `lagrange` entry of the `mix.lock` of the repository the `health: [host_repo:]` setting names, else
from the `commit` line of the host's source record. For each host whose stamp is missing, unknown to the Lagrange
checkout, or lacks the pin, for longer than `stamp_lag_hours` (1) since the committer time of the host repository's
newest commit that changed that pin (else the source record's modification time), it SHALL find
`delivery:stamp:HOST` naming the host, the stamp, the pin, the age and `mix host.converge --tags lane_gate`, as one
alert item of `coding-loop/FR-1617`, closed once the stamp holds the pin. A host that does not answer SHALL be logged as
unknown and SHALL give the finding, with the stamp `unknown`, only on its third pass in a row unread.

#### Scenario: a stale stamp past the bound is one alert {#coding-loop/FR-2134/S1}
- **GIVEN** a fixture host repository whose pin moved to commit P 90 minutes ago and a local stamp at commit S, an ancestor of P
- **WHEN** the health pass runs
- **THEN** it opens one `delivery:stamp:HOST` alert naming the host, S, P and the age, and the next pass with the stamp at P closes it

#### Scenario: a recent move or a current stamp gives nothing {#coding-loop/FR-2134/S2}
- **GIVEN** the fixture of S1 with the pin moved 30 minutes ago, and then with the stamp at P
- **WHEN** the health pass runs each time
- **THEN** it finds no `delivery:stamp:` finding

#### Scenario: a check host is read through its usage {#coding-loop/FR-2134/S3}
- **GIVEN** a check host whose `lagrange-lane-gate` usage names `scripts of lagrange S`, and a second that does not answer
- **WHEN** the health pass runs three times past the bound
- **THEN** the first host has an alert from the first pass, and the second only from the third, with the stamp `unknown`

#### Scenario: no host repository falls back to the source record {#coding-loop/FR-2134/S4}
- **GIVEN** no `host_repo:` setting and a source record naming P, written 2 hours ago, and a stamp at S
- **WHEN** the health pass runs
- **THEN** it finds `delivery:stamp:HOST` naming S and P

### Requirement: `coding-loop/FR-2151` - an answer to a stalled run is recorded and queues a restart

`mix lagrange.loop answer RUN TEXT` and `answer --runs` SHALL record the decision for a stalled run that is its change's newest loop, under the item lock, on the open `stalled:CHANGE:LOOP` item when there is one and otherwise on a hold item with target `restart:RUN`, and SHALL print `restart queued` for that run. In a `--runs` list such a run SHALL count as recorded. A stalled run that is not its change's newest loop SHALL be refused with the loop that superseded it.

#### Scenario: a stalled run takes an answer {#coding-loop/FR-2151/S1}
- **GIVEN** a change whose newest loop stalled and whose `stalled:` item is open
- **WHEN** `answer RUN TEXT` runs for that loop's run
- **THEN** the item carries the decision, the command prints `restart queued` and exits 0

#### Scenario: a stalled run in a batch is recorded {#coding-loop/FR-2151/S2}
- **GIVEN** a waiting run A and a stalled run B that is its change's newest loop
- **WHEN** `answer --runs A,B TEXT` runs
- **THEN** both are recorded, B's line says `restart queued`, and the command exits 0

#### Scenario: a superseded stalled run is refused {#coding-loop/FR-2151/S3}
- **GIVEN** a stalled run whose change has a newer loop
- **WHEN** `answer RUN TEXT` runs
- **THEN** it is refused naming the newer loop and nothing is recorded

### Requirement: `coding-loop/FR-2152` - the watch restarts an answered stalled change with the answer first

At its next tick with room, the watch SHALL start the change of a decided `coding-loop/FR-2151` item from the answered loop's branch, under the limits, claims and locks of any start. The coder's first prompt SHALL carry the answer text and the stall's finding. The restart SHALL NOT use a stall retry, and the stalls after it SHALL count from one. The item SHALL close when the loop starts. When the change has a newer loop, is not approved, or its run was withdrawn, the item SHALL close with that reason and nothing SHALL start.

#### Scenario: the answer opens the restarted loop {#coding-loop/FR-2152/S1}
- **GIVEN** a decided item for a stalled run with answer `use the cached fixture`, and room on the host
- **WHEN** the watch ticks
- **THEN** a loop of the change starts from the stalled loop's branch, its first prompt contains `use the cached fixture` and the finding, and the item is closed

#### Scenario: a final stall answered starts a fresh count {#coding-loop/FR-2152/S2}
- **GIVEN** a change stalled 3 times with `stall_retries: 2`, whose final item was answered, and whose restarted loop stalls once more on the same finding
- **WHEN** the watch ticks after a base move
- **THEN** the head counts 1 stall and retries, and no person item opens

#### Scenario: a change withdrawn after the answer starts nothing {#coding-loop/FR-2152/S3}
- **GIVEN** a decided item for a stalled run whose change is no longer approved
- **WHEN** the watch ticks
- **THEN** no loop starts and the item closes naming the change's status

### Requirement: `coding-loop/FR-668` - an answer takes a slot no other run of its loop holds

When `mix lagrange.loop answer` or the watch's delivery of a decision
(`coding-loop/FR-462`) resumes a run whose loop's recorded worktree is a
slot of a pool, the answer SHALL run in that slot only while its owner
file names the loop and no other task run of the loop is `running`.
Otherwise it SHALL take a free slot of the pool as `coding-loop/FR-587`
states, writing the loop as the slot's owner and recording the slot's
path on the loop, and SHALL NOT switch, reset or clean the held slot.
When no slot frees before the wait's deadline, the answer SHALL refuse
with the line that names the pool, the run SHALL stay `waiting` with its
answer kept, and no turn SHALL run.

#### Scenario: a second answer of one loop takes a free slot {#coding-loop/FR-668/S1}
- **GIVEN** a pool of 2 slots, a loop with two parked runs, and the first run's answer turn running in slot 1 with an uncommitted file
- **WHEN** a person answers the second run during that turn
- **THEN** the second run's turn runs in slot 2 on its own branch, and slot 1 stays on the first run's branch with its file, owned by the loop

#### Scenario: with no free slot the second answer refuses {#coding-loop/FR-668/S2}
- **GIVEN** the loop of S1 in a pool of 1 slot, `slot_wait_minutes` of 1 and a stubbed clock
- **WHEN** the second run is answered during the first run's answer turn and a minute passes
- **THEN** the answer returns an error naming `no free slot of` the pool, no turn runs for it, the second run is `waiting`, and slot 1 stays on the first run's branch with its file

### Requirement: `coding-loop/FR-10298` - a change whose rest waits on another change moves it to a follow-up and is archived

When a change has at least one ticked task and every open task is either deferred by `{later: REASON}` (`verification/FR-9167`) or held by a waiting run whose `held` verdict names `change:X`, and at least one is held, the runner SHALL write a draft change `<change>-followup` (the next free name when it exists) holding the held task lines unchanged, with `depends_on` naming each holder, SHALL remove those lines from the change's `tasks.md`, commit both, withdraw the held runs and record a `followup` event (`coding-loop/FR-041`) naming the draft, the tasks and the holders, and SHALL then finish the change through the normal archive path (`coding-loop/FR-640`). A deferred task SHALL stay in the change. A change with an open task that is neither deferred nor held SHALL NOT be split.

#### Scenario: a held task moves and the change archives {#coding-loop/FR-10298/S1}
- **GIVEN** approved change c with task 1.1 ticked and task 1.2 open, held on `change:d`
- **WHEN** the runner runs c
- **THEN** draft `c-followup` holds task 1.2 and depends on d, c is archived without 1.2, and the held run is withdrawn

#### Scenario: only a change whose every open task waits elsewhere is split {#coding-loop/FR-10298/S2}
- **GIVEN** a ticked task and an open task that is neither deferred nor held, or no ticked task, or only deferred open tasks
- **WHEN** the runner reads the change
- **THEN** it moves no task

### Requirement: `coding-loop/FR-10299` - status lists the archive-ready changes and why each is not archived

`mix lagrange.loop status` SHALL print, under `Archive-ready:`, one line per open change whose every task is ticked or deferred, or whose open tasks `coding-loop/FR-10298` would move, naming the change and why it is not archived yet: its last finish event (`finish_parked` with its reason, `archive_refused`, `land_red` with its first finding, `rest_refused`, `harness_fault`, or `archived` with its commit and not landed), else that no finish has run.

#### Scenario: a stuck archive is visible {#coding-loop/FR-10299/S1}
- **GIVEN** change c with task 1.1 ticked and task 1.2 held on `change:d`
- **WHEN** status runs, and again after a `finish_parked` event of c
- **THEN** the line for c says no finish has run, then names `finish_parked` and its reason

### Requirement: `coding-loop/FR-804` - a dependency bump gets a lane, and an inbox item only when it is red

`mix lagrange.loop deps_drift` SHALL read the candidates of
`testing/FR-1385` on the base tip and, for each one whose branch
`lane/deps-<package>-<version>` the server does not hold, open that lane
from the base tip, apply the bump (the lock's writer of `testing/FR-938`
with the package for an advisory, the requirement in `mix.exs` raised to
the release for a breaking release), commit it and run the lane's
precommit and prepush. It SHALL push every lane it committed to the server.
A lane whose gates pass SHALL record one `deps_bump` event with the package,
the version and `passed`, and SHALL open no inbox item. A lane whose bump,
commit or gate fails SHALL record the event with `failed` and open one inbox
item of kind `dependency` keyed `deps:<package>:<version>`, naming the
failing step and its log. A candidate whose branch the server holds SHALL
be skipped.

#### Scenario: a green bump opens a lane and no item {#coding-loop/FR-804/S1}
- **GIVEN** one advisory candidate and a bump whose precommit and prepush pass
- **WHEN** `mix lagrange.loop deps_drift` runs
- **THEN** the server holds `lane/deps-<package>-<version>` with one commit changing the lock, a `deps_bump` event records `passed`, and the inbox holds no `dependency` item

#### Scenario: a red bump opens an item {#coding-loop/FR-804/S2}
- **GIVEN** one breaking-release candidate whose prepush fails
- **WHEN** the command runs
- **THEN** the lane is pushed, the event records `failed`, and one inbox item of kind `dependency` keyed `deps:<package>:<version>` names the prepush and its log

#### Scenario: a lane the server holds is not opened again {#coding-loop/FR-804/S3}
- **GIVEN** the server already holds the candidate's lane branch
- **WHEN** the command runs again
- **THEN** it opens no lane, records no event and opens no item for that candidate

### Requirement: `coding-loop/FR-391` - a claim is taken and dropped for a named branch from any checkout

`mix lagrange.loop claim --branch NAME CHANGE` SHALL take the claim on
CHANGE for the branch NAME, and `mix lagrange.loop release --branch NAME
CHANGE` SHALL drop it, from any checkout, including one whose `HEAD`
names no branch. `claim --branch` SHALL otherwise behave as
`claim CHANGE` does (`coding-loop/FR-241`): `ok` when NAME already holds
the claim, a refusal naming the holder when another holds it, and the
same message and non-zero exit when the remote does not answer. `release
--branch NAME CHANGE` SHALL drop the claim only when its branch is NAME,
on whatever host the claim was made, and otherwise SHALL refuse naming
the holder and drop nothing; `release --force --branch NAME CHANGE` and
`release --force CHANGE` SHALL drop it whoever holds it. NAME SHALL be a
valid branch name that does not begin with `loop:`; any other SHALL be
refused before the remote is read. A claim taken with `--branch` SHALL
record no checkout, so the rule of `coding-loop/FR-241` that drops a
claim of a vanished checkout or branch SHALL NOT apply to it. The forms
without `--branch` SHALL be unchanged, including the refusal when the
checkout's `HEAD` names no branch.

#### Scenario: the loop clone claims for a lane {#coding-loop/FR-391/S1}
- **GIVEN** a checkout with a detached `HEAD`, and an approved change C with no claim
- **WHEN** `mix lagrange.loop claim --branch lane/x C` runs there, and then the watch ticks
- **THEN** `refs/claims/C` exists on the shared remote held by `lane/x`, the command exits zero and names `lane/x`, and the watch starts no loop and no plan run for C

#### Scenario: the lane releases from another host {#coding-loop/FR-391/S2}
- **GIVEN** a claim on C made with `--branch lane/x` on host `loophost`, and a checkout on host `laptop`
- **WHEN** `mix lagrange.loop release --branch lane/y C` runs there, and then `release --branch lane/x C`
- **THEN** the first refuses naming `lane/x on loophost` and leaves the claim; the second drops it

#### Scenario: a taken change is refused with its holder {#coding-loop/FR-391/S3}
- **GIVEN** a claim on C held by the watch, and one on D held by `lane/y`
- **WHEN** `mix lagrange.loop claim --branch lane/x C` and `claim --branch lane/x D` run, then `claim --branch lane/y D`
- **THEN** the first two refuse naming their holders and change nothing, and the third exits zero

#### Scenario: a name that is not a branch is refused {#coding-loop/FR-391/S4}
- **GIVEN** a detached checkout and a remote that would answer
- **WHEN** `mix lagrange.loop claim --branch "loop:/x" C` and `claim --branch "a b" C` run
- **THEN** both refuse before any remote read and no `refs/claims/C` exists

#### Scenario: the plain forms are as before {#coding-loop/FR-391/S5}
- **GIVEN** a checkout with a detached `HEAD`
- **WHEN** `mix lagrange.loop claim C` runs
- **THEN** it refuses with "detached HEAD names no branch to claim for; check out a branch first" and takes nothing

#### Scenario: a named claim is not dropped as a gone checkout {#coding-loop/FR-391/S6}
- **GIVEN** a claim on C made with `--branch lane/x` two hours ago on this host, where no branch `lane/x` exists
- **WHEN** a second lane runs `mix lagrange.loop claim C`
- **THEN** the claim is refused naming `lane/x`

#### Scenario: a silent remote {#coding-loop/FR-391/S7}
- **GIVEN** a remote that does not answer
- **WHEN** `mix lagrange.loop claim --branch lane/x C` and `release --branch lane/x C` run
- **THEN** they say `no claim taken: remote did not answer` and `no claim dropped: remote did not answer` and exit non-zero

### Requirement: `coding-loop/FR-392` - `status` lists the claims with their branch and `inbox` shows each one the loop does not hold

`mix lagrange.loop status` SHALL list every live claim, one line per
claim, with the change, the holder's branch, its host and the age of the
claim, and its JSON form SHALL carry the same as a `claims` list; with no
claim it SHALL list none and say so. `mix lagrange.loop inbox` SHALL
show, for each live claim the watch of this checkout does not hold, one
row addressed to `none`, of kind `claim`, that names the change, the
branch, the host and the age and gives the command that drops it (`mix
lagrange.loop release --branch NAME CHANGE`). A claim row SHALL NOT run
`on_wait` and SHALL NOT keep the loop idle report open. A lapsed claim
(`coding-loop/FR-241`, `coding-loop/FR-344`) SHALL appear in neither.
When the remote does not answer, both SHALL show no claims and fail
nothing.

#### Scenario: status lists a claim with its branch {#coding-loop/FR-392/S1}
- **GIVEN** a claim on C for `lane/x` made on `laptop` 10 minutes ago and the watch's claim on D
- **WHEN** `mix lagrange.loop status` runs, and then with `--json`
- **THEN** both name C with `lane/x`, `laptop` and an age of about 10 minutes, and D with the loop as its holder

#### Scenario: inbox shows a lane's claim and not the loop's {#coding-loop/FR-392/S2}
- **GIVEN** the claims of S1
- **WHEN** `mix lagrange.loop inbox` runs
- **THEN** one `none` row of kind `claim` names C, `lane/x`, `laptop` and `mix lagrange.loop release --branch lane/x C`, none names D, and `on_wait` did not run

#### Scenario: no claims, a lapsed claim, a silent remote {#coding-loop/FR-392/S3}
- **GIVEN** a remote with no claim, then one holding only a lapsed claim, then one that does not answer
- **WHEN** `status` and `inbox` run against each
- **THEN** none of them lists a claim and none fails, and `inbox` says nothing waits when nothing else does

### Requirement: `coding-loop/FR-510` - gc frees a loop none of whose runs is parked

`mix lagrange.loop gc` SHALL count a loop as parked only while one of its
task runs is `waiting` or `stalled`. A loop whose recorded outcome is
`waiting` or `stalled` and none of whose task runs is SHALL be treated as
an ended loop: its worktree SHALL be removed when it has no uncommitted
changes and kept and named when it has, and its branches SHALL be
offered for deletion. Before gc deletes an ended loop's `loop/` or `plan/`
branch whose head the base does not hold, it SHALL write that head to
`refs/loop-attic/<branch>` and SHALL print the branch, the number of its
commits the base lacks and the attic ref. When that ref already holds a
commit the head is not part of, gc SHALL leave it and SHALL write the head
to `refs/loop-attic/<branch>-<first 8 of the head>`. gc SHALL NOT delete a
branch whose attic write failed.

#### Scenario: a waiting loop whose runs all converged {#coding-loop/FR-510/S1}
- **GIVEN** a loop with outcome `waiting`, every task run of it `converged`, a clean worktree and a branch the base holds
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch are gone and gc does not list the loop as parked

#### Scenario: unlanded commits are kept {#coding-loop/FR-510/S2}
- **GIVEN** the loop of S1 whose branch holds 3 commits the base lacks
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch is gone, `refs/loop-attic/<branch>` points at its old head, and the output names the branch, `3 commits` and the ref

#### Scenario: a waiting loop with a waiting run {#coding-loop/FR-510/S3}
- **GIVEN** a loop with outcome `waiting` and one task run `waiting`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branches remain and gc lists the loop as parked

#### Scenario: the branch grew after an earlier copy {#coding-loop/FR-510/S4}
- **GIVEN** the loop of S2 whose `refs/loop-attic/<branch>` holds an older commit of the branch
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch is gone, that ref still holds the older commit, `refs/loop-attic/<branch>-<first 8 of the head>` holds the head, and gc exits 0

### Requirement: `coding-loop/FR-511` - gc reports what it did, not what it planned

`mix lagrange.loop gc` SHALL NOT offer to delete a branch that is checked
out in a worktree it keeps; it SHALL list such a branch as `kept branch
B: checked out at PATH`. After it runs a removal, gc SHALL print
`removed` for a worktree or a branch only when it is gone, and for each
removal that did not happen SHALL print `could not remove X: REASON`,
REASON being git's first line, SHALL go on with the rest, and SHALL exit
non-zero. `--dry-run` SHALL print the same plan with `would remove` and
change nothing.

#### Scenario: a branch checked out in a kept worktree {#coding-loop/FR-511/S1}
- **GIVEN** a `loop/` branch the base holds, checked out in a worktree gc keeps as parked
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the branch remains, the output reads `kept branch` with the worktree's path, no line says `removed branch` for it, and gc exits 0

#### Scenario: a removal git refuses {#coding-loop/FR-511/S2}
- **GIVEN** two ended loops' branches, one of which git refuses to delete
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the other branch is gone and printed as removed, the refused one is printed as `could not remove` with git's reason, and gc exits non-zero

### Requirement: `coding-loop/FR-2256` - a deps fetch failure is its own cause

A gate run whose log shows a deps fetch that could not find the pinned commit ("reference is not a tree" or "not our ref") SHALL carry the cause `deps_fetch` and the class `harness` in the `coding-loop/FR-1925` report, and SHALL NOT be reported with an unknown cause.

#### Scenario: the pinned commit is missing on the fetch route {#coding-loop/FR-2256/S1}
- **GIVEN** a gate run whose `mix deps.get` failed with "fatal: reference is not a tree: 39113bdf38"
- **WHEN** the gate time report reads the run
- **THEN** its cause is `deps_fetch` and its class is `harness`

### Requirement: `coding-loop/FR-10324` - every watch tick step runs isolated

The watch SHALL run each tick step so that a raise, throw or exit in it
opens one critical `tick-step:NAME` item naming the step and lets every
other step run. A tick with a failed step or a held tick SHALL NOT stamp
the watch's liveness; a complete tick SHALL close the items of the steps
that passed.

#### Scenario: one step raises alone {#coding-loop/FR-10324/S1}
- **GIVEN** a repository whose clean tick lists its steps
- **WHEN** each step in turn raises
- **THEN** every other step runs, one critical item names the step and the tick is not complete
- **AND** the next clean tick is complete and closes the items

#### Scenario: the whole tick raises {#coding-loop/FR-10324/S2}
- **GIVEN** a repository
- **WHEN** the tick itself raises
- **THEN** the watch returns a decision that starts nothing and one critical item names the tick

### Requirement: `coding-loop/FR-10325` - every health check runs isolated

The health pass SHALL run each check so that a raise in it is one critical
finding `health-check:NAME` naming the check, and every other check SHALL
still run. A pass SHALL NOT close an item a raised check found before: it
stays open until that check runs and no longer finds it. While any check
raised, an item whose finding check is not recorded SHALL stay open too.

#### Scenario: one check raises alone {#coding-loop/FR-10325/S1}
- **GIVEN** a pass whose disk check finds a path under its floor
- **WHEN** each check in turn raises
- **THEN** each gives one finding naming it and the disk finding is still made
- **AND** an item the raised check found before stays open, the same row, until a pass in which that check runs and no longer finds it

### Requirement: `coding-loop/FR-10326` - every hold carries an until

Every hold SHALL have an `until`. A hold placed without one SHALL take the
time its `lifts: "itself at ISO"` names, else a day for a hold that lifts
itself and a week for any other. A limit hold SHALL carry its reset in
`until`, and the limit read SHALL use it, never the `lifts` text. Every hold
the code places SHALL pass an `until` or a `lifts` form a lifter reads.

#### Scenario: holds get bounds {#coding-loop/FR-10326/S1}
- **GIVEN** a limit refusal with a reset, a load hold and a person's pause
- **WHEN** each is placed
- **THEN** the limit hold's until is its reset, the load hold's is a day away and the pause's a week away

#### Scenario: a limit hold with another lifts {#coding-loop/FR-10326/S2}
- **GIVEN** a `limit:` hold whose lifts names no time
- **WHEN** a turn reads the account's limit
- **THEN** the read returns its until and raises nothing

#### Scenario: every placement names an exit {#coding-loop/FR-10326/S3}
- **GIVEN** the loop's source
- **WHEN** each hold placement is read
- **THEN** each passes an until or a lifts form a lifter reads

### Requirement: `coding-loop/FR-10327` - the watch gives every expired hold an exit

Each tick SHALL lift every hold that lifts itself and is past its `until`,
and SHALL keep open one critical `hold-expired:` item for a person for each
other hold of the repository past its `until`, closed once the hold is
lifted or placed again with a later `until`. A hold mirrored from the
`hold:` line of a change's file SHALL raise no such item: it ends when the
line is removed or its lift condition is met, and `status` lists it with
its age. The items open for such holds SHALL close on the next tick.

#### Scenario: expired holds are lifted or escalated {#coding-loop/FR-10327/S1}
- **GIVEN** an expired limit hold, an expired pause and a pause within its bound
- **WHEN** the watch ticks
- **THEN** the limit hold is lifted, the expired pause has one critical person item and the other pause none
- **AND** once the pause is lifted the next tick closes its item

#### Scenario: random sequences end or wait on a person {#coding-loop/FR-10327/S2}
- **GIVEN** a random sequence of limit hits, holds, answers on this host, another host, an old boot or a dead process, crashes and clock moves, each followed by a tick
- **WHEN** the clock passes the largest bound and the watch ticks
- **THEN** every run ended, runs under a live owner or waits on its ask, and every hold is lifted, waits on an open critical person item or is written in a change's file

### Requirement: `coding-loop/FR-10328` - a limit refusal during a delivery is a wait

A usage limit or egress refusal while a recorded answer is delivered SHALL
leave the run waiting with its ask, SHALL keep the decision recorded and
SHALL count toward no delivery try.

#### Scenario: an answer survives a limit window {#coding-loop/FR-10328/S1}
- **GIVEN** a parked run with a recorded answer and a CLI that refuses for egress
- **WHEN** the answer is delivered four times
- **THEN** each delivery is a limit wait, the run waits and the decision is still recorded

### Requirement: `coding-loop/FR-10329` - an answer process is live only where it runs

The reap SHALL count an answer process as live only when it runs on this
host under this boot with its recorded start time, or when it ran on another
host that holds a live key of the loop. Any other running run of an ended
loop SHALL be reaped.

#### Scenario: answered on another host {#coding-loop/FR-10329/S1}
- **GIVEN** a running run of an ended loop answered on a host that holds no key of it
- **WHEN** the watch ticks
- **THEN** the run is reaped back to its ask, the reason naming that host

#### Scenario: answered before a restart {#coding-loop/FR-10329/S2}
- **GIVEN** a running run of an ended loop answered under an earlier boot by a pid that lives now
- **WHEN** the watch ticks
- **THEN** the run is reaped back to its ask

### Requirement: `coding-loop/FR-427` - a `hold:` in a change's metadata keeps the loop off it

While the base the watch reads sets `hold: REASON` in a change's `.openspec.yaml`, the watch SHALL claim nothing, start no code loop and no plan run for that change, and `status` SHALL list it as held with the reason, `file at SHA8`, its `hold_by` and that a commit removing `hold:` lifts it. A running loop of a held change SHALL start no further agent turn: before each turn it starts, the runner SHALL read the change's active holds, and on finding one it SHALL finish the loop `stopped` (`coding-loop/FR-397`) with the hold's reason, keeping its worktree, its commits and its claim. Once the base no longer sets `hold:`, the next tick SHALL treat the change as it would without the key. `mix lagrange.loop run CHANGE` run by a person SHALL start a held change and print the hold it passes over, and run with `--by orchestrator` SHALL be refused naming the hold.

#### Scenario: a held change does not start {#coding-loop/FR-427/S1}
- **GIVEN** approved, startable change C whose `.openspec.yaml` on the base sets `hold: waiting for the owner's review`
- **WHEN** the watch ticks twice
- **THEN** no claim on C is taken, no loop starts for C, and `status` lists C as held with the reason, `file at <base sha8>`, `hold_by person` and the commit that lifts it

#### Scenario: a running loop stops at its next turn {#coding-loop/FR-427/S2}
- **GIVEN** a loop running task 1.1 of C, and then a commit on the base that sets `hold:` in C's `.openspec.yaml`
- **WHEN** the watch ticks and the runner reaches the end of the running turn
- **THEN** no new turn starts, the loop finishes `stopped` with the hold's reason, its branch and worktree are unchanged, and the claim on C stays

#### Scenario: a commit lifts the hold {#coding-loop/FR-427/S3}
- **GIVEN** C held as in S1
- **WHEN** a commit removing `hold:` lands on the base and the watch ticks
- **THEN** the watch claims and starts C, and `status` lists no hold on C

#### Scenario: a person's run passes over the hold {#coding-loop/FR-427/S4}
- **GIVEN** C held as in S1
- **WHEN** a person runs `mix lagrange.loop run C`, and then the orchestrator runs `mix lagrange.loop run C --by orchestrator`
- **THEN** the first starts a loop and prints the hold it passes over, and the second exits 1 naming the hold and starts nothing

### Requirement: `coding-loop/FR-428` - a file hold and a database hold stand side by side

A change SHALL be held while any hold on it stands, from its file (`coding-loop/FR-427`) or from the loop's database (`coding-loop/FR-396`), and lifting one SHALL NOT lift the other. `status` SHALL list each hold on its own line with its source, `file at SHA8` with its `hold_by`, or `database` with its `--by` and the time it was placed, and with what lifts it. `mix lagrange.loop resume --change C` SHALL lift only database holds and, while a file hold remains, SHALL print that C stays held by its file and what lifts it.

#### Scenario: both holds, lifted one at a time {#coding-loop/FR-428/S1}
- **GIVEN** C with `hold:` on the base and a database hold `change:C` placed by the orchestrator
- **WHEN** `status` runs, then `resume --change C` and the watch ticks, then a commit removes `hold:` and the watch ticks
- **THEN** `status` first lists two holds with their sources; after `resume` it prints that C stays held by its file and C does not start; after the commit C starts

#### Scenario: a database hold alone {#coding-loop/FR-428/S2}
- **GIVEN** C with no `hold:` and a database hold `change:C`
- **WHEN** `status` runs
- **THEN** it lists one hold on C with the source `database`, its `--by`, its time and `resume --change C`

### Requirement: `coding-loop/FR-429` - `hold` and `unhold` write the key, and the person lifts the person's hold

`mix lagrange.loop hold CHANGE --reason TEXT [--by orchestrator]` SHALL set `hold: TEXT` and `hold_by:` (`person`, or `orchestrator` with `--by orchestrator`) in the change's `.openspec.yaml`, and `mix lagrange.loop unhold CHANGE [--by orchestrator]` SHALL remove both keys, each in one commit that changes nothing else, with the trailer `Hold-Set-By:` or `Hold-Lifted-By:`, landed as `priority` lands (`coding-loop/FR-055`). `unhold --by orchestrator` SHALL be refused for a hold whose `hold_by` is `person` or absent, naming the person as the one who lifts it, and SHALL lift a hold whose `hold_by` is `orchestrator`. Both commands SHALL be refused under `GATEHOUSE_ACTOR` `agent` or `runner`, and a refused command SHALL leave the base and the working tree as they were.

#### Scenario: the orchestrator holds and lifts its own hold {#coding-loop/FR-429/S1}
- **GIVEN** approved change C with no hold
- **WHEN** `hold C --reason "worked in a lane" --by orchestrator` runs, then `unhold C --by orchestrator`
- **THEN** the first commit changes only C's `.openspec.yaml`, adding `hold: worked in a lane` and `hold_by: orchestrator` with `Hold-Set-By: orchestrator`, and the second removes both with `Hold-Lifted-By: orchestrator`

#### Scenario: the orchestrator cannot lift the person's hold {#coding-loop/FR-429/S2}
- **GIVEN** C whose `.openspec.yaml` sets `hold: owner review` and no `hold_by`
- **WHEN** `unhold C --by orchestrator` runs
- **THEN** it exits 1 naming the person, makes no commit, and the file is unchanged; `unhold C` run by the person then removes the key

#### Scenario: an agent is refused {#coding-loop/FR-429/S3}
- **GIVEN** `GATEHOUSE_ACTOR=agent`
- **WHEN** `hold C --reason x` runs
- **THEN** it exits 1 naming the actor and makes no commit

### Requirement: `coding-loop/FR-430` - a task marked `{hold: REASON}` or `{skip: REASON}` is not run

The task picker SHALL start no run for an open task marked `{hold: REASON}` nor for any open task after it in `tasks.md` order, and SHALL start no run for an open task marked `{skip: REASON}` while it goes on to the tasks after it, as `coding-loop/FR-235` does for an attended task. It SHALL record one `skipped` event naming the marker and the reason for each task it passes over, `status` SHALL list each once, and a change with such a task SHALL end `waiting`, SHALL NOT be finished or landed, and SHALL hold its dependents. A task SHALL count as marked when its line carries the marker in the `tasks.md` of the base the watch last read or of the run's own tree, so a marker removed only on a loop branch still holds.

#### Scenario: a hold is a barrier {#coding-loop/FR-430/S1}
- **GIVEN** open tasks 1.1, 1.2 `{hold: review the schema first}` and 1.3
- **WHEN** the loop runs the change
- **THEN** only 1.1 gets a run, skipped events name 1.2 with its reason and 1.3 as behind the hold of 1.2, and the loop ends `waiting`

#### Scenario: a skip is a gap {#coding-loop/FR-430/S2}
- **GIVEN** open tasks 1.1, 1.2 `{skip: needs the vendor's key}` and 1.3
- **WHEN** the loop runs the change
- **THEN** 1.1 and 1.3 get runs, a skipped event names 1.2 with its reason, and the loop ends `waiting` without a finish gate

#### Scenario: a marker removed on the loop branch {#coding-loop/FR-430/S3}
- **GIVEN** task 1.2 marked `{hold: x}` on the base and a loop branch whose `tasks.md` drops the marker
- **WHEN** the picker runs in that loop
- **THEN** 1.2 gets no run and the skipped event names the base's marker

### Requirement: `coding-loop/FR-12296` - a pause of the whole loop holds every start of an agent

While a hold on `all` stands for a repository, its watch SHALL start no agent process of any kind: no new change, no repair of main or of a train, no review of a train, and no delivery to a parked, answered or stopped run. A held start SHALL count as no failure. A recorded answer SHALL be kept and delivered after the lift. A process that runs at the moment of the pause SHALL end by itself. Work without an agent, landing among it, SHALL go on. A loop a person starts by command SHALL NOT be refused.

#### Scenario: a new change waits for the lift {#coding-loop/FR-12296/S1}
- **GIVEN** a planned change and a hold on `all`
- **WHEN** the watch ticks, the hold is lifted and the watch ticks again
- **THEN** the first tick starts nothing and the second starts the change

#### Scenario: a repair of a red main waits for the lift {#coding-loop/FR-12296/S2}
- **GIVEN** a red main and a hold on `all`
- **WHEN** the watch ticks three times, the hold is lifted and the watch ticks again
- **THEN** no repair starts under the hold, its item names the pause and counts no failure, and the last tick starts the repair

#### Scenario: neither a review nor a repair of a train starts {#coding-loop/FR-12296/S3}
- **GIVEN** a landing no review has read and a hold on `all`
- **WHEN** the watch ticks, or a review that ran at the pause reports a blocking money finding
- **THEN** no review and no repair starts, the finding is an inbox item that names the pause, and the review starts after the lift

#### Scenario: an answer is kept and delivered after the lift {#coding-loop/FR-12296/S4}
- **GIVEN** a parked run answered by a person, or by the watch itself, under a hold on `all`
- **WHEN** the watch ticks, the hold is lifted and the watch ticks again
- **THEN** no delivery starts under the hold, the answer stays recorded, and the last tick delivers it

#### Scenario: landing goes on {#coding-loop/FR-12296/S5}
- **GIVEN** a queued landing and a hold on `all`
- **WHEN** the watch ticks
- **THEN** the lander starts

### Requirement: `coding-loop/FR-12297` - static steps the host stopped judge no tip

When the static steps of a main tip end because the host had no room, at a deadline or by a kill (exit 75, 124, 137 or 143), the watch SHALL record no verdict for the tip, SHALL start no repair for it and SHALL judge it again on a later tick.

#### Scenario: a lost check is made again {#coding-loop/FR-12297/S1}
- **GIVEN** a main tip whose static steps end with 75, 124 or 137
- **WHEN** the watch ticks again and the steps end with 1
- **THEN** the lost checks left no verdict and the last one records the tip red

### Requirement: `coding-loop/FR-826` - a refused runner commit is judged by its cause

When the runner's commit of a task fails, the runner SHALL read the commit's output in this order: a line `Unable to create '...index.lock': File exists` SHALL make the runner wait 30 s and commit once more, and a second such failure SHALL park the run as the machine fault `git_lock` naming the lock file; a stale build named as `coding-loop/FR-745` names it SHALL take that path; otherwise the output SHALL be read by `Gate.parse/2`, and an `environment` kind SHALL park the run as that machine fault, agent findings SHALL resume the coder as a red check's findings do, and person findings SHALL park for a person. Only an output that names no step SHALL park with the `subject:` ask of `coding-loop/FR-606`.

#### Scenario: a held index lock is not the hook {#coding-loop/FR-826/S1}
- **GIVEN** a worktree whose git dir holds an `index.lock` that stays for the whole test
- **WHEN** the runner commits a task whose check passed
- **THEN** it tries twice 30 s apart on the fake clock, and the run waits with an ask beginning `the machine failed the gate (git_lock)` that names the lock file, and no ask holds `subject:`

#### Scenario: a lock that clears lets the second commit through {#coding-loop/FR-826/S2}
- **GIVEN** the worktree of S1 whose lock is removed during the 30 s wait
- **WHEN** the runner commits the task
- **THEN** the second commit succeeds and the task closes

#### Scenario: a hook red that names a step resumes the coder {#coding-loop/FR-826/S3}
- **GIVEN** a pre-commit hook that prints the step line `{"name":"credo","status":"failed","owner":"agent","findings":[{"file":"lib/a.ex","line":3,"message":"m"}]}` and exits 1
- **WHEN** the runner commits a task whose check passed
- **THEN** the coder's next prompt holds `lib/a.ex:3` and no inbox item asks for a subject

#### Scenario: a hook red of the machine parks as the machine {#coding-loop/FR-826/S4}
- **GIVEN** a pre-commit hook that prints a step line with `"status":"environment","kind":"disk"` and exits 1
- **WHEN** the runner commits a task whose check passed
- **THEN** the run waits with an ask beginning `the machine failed the gate (disk)`

### Requirement: `coding-loop/FR-827` - a task commit records the tree it checked and the tree it committed

The `closed` event of a task, and the `verdict` event of a refused commit, SHALL carry `checked_tree`, the tree the passing check ran on, and `commit_tree`, the tree the runner committed or tried to commit. When the two differ, the event SHALL carry `differs`, the paths that differ between them.

#### Scenario: a tick only adds tasks.md {#coding-loop/FR-827/S1}
- **GIVEN** a coder turn that leaves its task open in `tasks.md` and passes its check
- **WHEN** the runner ticks the task and commits it
- **THEN** the `closed` event's `checked_tree` and `commit_tree` differ and `differs` is the change's `tasks.md` alone

#### Scenario: a ticked turn commits the checked tree {#coding-loop/FR-827/S2}
- **GIVEN** a coder turn that ticks its task itself and passes its check
- **WHEN** the runner commits it
- **THEN** `checked_tree` equals `commit_tree` and the event carries no `differs`

### Requirement: `coding-loop/FR-352` - gc removes every worktree whose branch the base holds

`mix lagrange.loop gc` SHALL remove each clean worktree on a `plan/` or
`loop/` branch that the base branch holds and that no live run uses,
whether or not the loop store records it, and SHALL delete that branch.
A worktree with uncommitted changes SHALL be listed and kept.

A worktree is in use when a live run uses it, or when the loop store
holds a task run in state `waiting` or `stalled` whose loop names the
worktree or whose branch is the worktree's branch, whatever that
loop's outcome is. gc SHALL keep a worktree in use and its branch,
whether it is clean, merged or older than `worktree_ttl_days`, and
SHALL list it as `parked` with the run and its ask's first line. A
worktree that is clean and merged is not, by that alone, without work:
the parked diff lives under `refs/loop/<run>/<task>`.

Before it removes a worktree, gc SHALL list the files under it that its
own account cannot remove. It SHALL remove each such file owned by
another loop account by running the removal as that account through
`lagrange-as` (`deployment/FR-076`), and SHALL NOT use `sudo rm` or any
other account switch. When a file is owned by root or by an account
that is not a loop account, or a removal through `lagrange-as` fails,
gc SHALL leave the worktree registered and its tracked files whole,
SHALL report each path it could not remove with its owner, and SHALL
exit non-zero; it SHALL NOT leave a worktree partly deleted.

#### Scenario: an unrecorded merged worktree {#coding-loop/FR-352/S1}
- **GIVEN** a clean worktree on `loop/x` whose head the base holds and no loop row naming it
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch `loop/x` are gone

#### Scenario: a merged worktree with changes {#coding-loop/FR-352/S2}
- **GIVEN** the worktree of S1 with one modified file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree stays and gc names it as unclean

#### Scenario: a file of a second loop account {#coding-loop/FR-352/S3}
- **GIVEN** a merged worktree that holds a file owned by a second loop account
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the file is removed through `lagrange-as` as that account and the worktree is gone

#### Scenario: a root-owned file {#coding-loop/FR-352/S4}
- **GIVEN** a merged worktree that holds a root-owned file
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree is still listed by `git worktree list` with its tracked files intact, the output names the file and `root`, and gc exits non-zero

#### Scenario: a clean merged worktree of a parked run {#coding-loop/FR-352/S5}
- **GIVEN** a clean worktree on `plan/c/r1` at a commit the base holds, and a task run of loop r1 in state `waiting` whose loop ended `failed`
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** the worktree and the branch remain and gc lists it as parked

### Requirement: `coding-loop/FR-353` - a stale unmerged worktree is removed with its work kept

A run SHALL count as live when its recorded systemd unit is active, or,
when it records no unit, when its owner process exists. gc SHALL remove
a worktree of no live run whose last change is older than `loop:
[worktree_ttl_days:]` (default 3) after it has written the worktree's
uncommitted changes as a commit on `refs/loop-attic/<branch>`, and SHALL
keep the branch. The removal of the worktree follows the account and
failure rules of `coding-loop/FR-352`.
A worktree in use, as `coding-loop/FR-352` defines it, SHALL be kept
whatever its age.

#### Scenario: a live unit with a dead pid {#coding-loop/FR-353/S1}
- **GIVEN** a loop whose recorded unit is active and whose recorded owner pid does not exist
- **WHEN** gc plans
- **THEN** the loop is live and its worktree is kept

#### Scenario: an old dirty worktree {#coding-loop/FR-353/S2}
- **GIVEN** a worktree of no live run, 4 days old, on an unmerged branch with one uncommitted file
- **WHEN** gc runs
- **THEN** the worktree is gone, its branch remains, and `refs/loop-attic/<branch>` holds the file

#### Scenario: an old worktree of a stalled run {#coding-loop/FR-353/S3}
- **GIVEN** a worktree 5 days old of no live run whose loop has a task run in state `stalled`
- **WHEN** gc runs
- **THEN** the worktree remains and no `refs/loop-attic/` ref is written for it

### Requirement: `coding-loop/FR-293` - a change has at most one live loop

The loop's store SHALL hold at most one live loop per change of a
repository, enforced by a unique key in the database, not by a read
before a write. A loop is live while it is `running`, or `waiting` with
a task run that waits or runs. A `waiting` loop none of whose runs waits
or runs SHALL be finished by the next watch tick with the outcome of its
last run, and gives its keys back there; so does a withdrawal of its
last waiting run. Deliveries of one loop SHALL run one at a time.
Starting a loop SHALL take
that key for each of its changes in the same transaction that records
the loop, and a loop SHALL give its keys back in the transaction that
moves it to an outcome other than `waiting`.
A start that finds a change held by a `running` loop SHALL record no
loop and SHALL return a refusal naming the change and the loop that
holds it. A start that finds a change held by a `waiting` loop SHALL
leave that change out and record it held with the reason "waits on RUN"
(`coding-loop/FR-363`), and SHALL start the rest; when no change is
left, it SHALL record no loop and SHALL return a refusal naming the
change, the waiting loop and its ask. The watch SHALL record a refusal
as a `start_refused` event and go on with its tick, and `mix lagrange.loop
run` SHALL print it and exit non-zero.
A loop that is live but holds no key (one started before this
requirement) SHALL be stopped by the next watch tick: its unit stopped,
each of its runs' worktree diffs kept under the run's ref, and the loop
finished `failed` with an item naming the loop that holds the change.
The migration SHALL only add the key table. Each watch tick, after it
settles waiting loops, SHALL take the keys of the loops live by this
rule that hold none, newest first, all the keys of a loop's changes or
none of them, and only then stop the live loops left without a key.

#### Scenario: a second start of a live change is refused {#coding-loop/FR-293/S1}
- **GIVEN** loop A `running` on change C
- **WHEN** a second loop over C and D starts
- **THEN** no second loop is recorded, the refusal names C and A, and D has no live loop

#### Scenario: two starts at once take one key {#coding-loop/FR-293/S2}
- **GIVEN** no live loop on change C
- **WHEN** two processes start a loop over C at the same moment
- **THEN** exactly one loop over C is live and the other start is refused

#### Scenario: a duplicate watch tick starts nothing twice {#coding-loop/FR-293/S3}
- **GIVEN** change C startable, and two watch ticks of one repository run at once
- **WHEN** both ticks finish
- **THEN** C has one live loop, one `start_refused` event names C, and neither tick crashed

#### Scenario: an old duplicate is stopped and keeps its work {#coding-loop/FR-293/S4}
- **GIVEN** loops A and B live on change C, A older, both started before the key existed, and A's run holding an uncommitted diff
- **WHEN** the store is migrated and the watch ticks
- **THEN** B holds C, A's unit is stopped, A's diff is under its run's ref, A is finished `failed`, and the inbox names B

#### Scenario: a parked loop keeps its change {#coding-loop/FR-293/S5}
- **GIVEN** loop A `waiting` on the ask "which lot?" for change C
- **WHEN** the watch ticks and a person runs `mix lagrange.loop run C`, a start over C alone
- **THEN** no second loop over C is recorded, the refusal names A and "which lot?", and A still holds C

#### Scenario: a waiting loop with no open run is settled {#coding-loop/FR-293/S6}
- **GIVEN** loop A `waiting` on change C whose runs all ended, the newest `converged`
- **WHEN** the watch ticks
- **THEN** A is finished `converged`, C has no key, and a start of a loop over C is not refused

#### Scenario: deliveries of one loop run one at a time {#coding-loop/FR-293/S7}
- **GIVEN** loop A `waiting` with runs R1 and R2, each holding a recorded answer, and room for two deliveries
- **WHEN** the watch ticks, and ticks again after R1's delivery ends
- **THEN** the first tick starts R1's delivery only, the later tick starts R2's, and no `fenced` event names A

### Requirement: `coding-loop/FR-294` - a loop moves through named states

A loop SHALL be in exactly one of `running`, `waiting`, `converged`,
`stalled`, `refused`, `failed` and `stopped`, and SHALL start in
`running`. It
SHALL move from `running` to `waiting` or to an outcome, from `waiting`
back to `running` when a queued answer is delivered, and from `waiting`
to an outcome. A move the store does not allow SHALL leave the loop
unchanged, SHALL record a `transition_refused` event naming the loop,
both states and the action, and SHALL return an error naming the
refused move to the caller, which handles it and SHALL NOT crash. A
running loop SHALL be stored with no outcome, and a row stored with no
outcome SHALL read as `running`, so that a loop on older code that
shares the store still reads it as live.

#### Scenario: a finished loop is not finished again {#coding-loop/FR-294/S1}
- **GIVEN** loop A finished `failed` by the watch's orphan check
- **WHEN** the crash handler finishes A `failed` again
- **THEN** A stays `failed`, the second finish returns an error naming the move from `failed` to `failed`, one `transition_refused` event names A, `failed` and `failed`, and the watch's tick goes on

#### Scenario: an old row reads as running {#coding-loop/FR-294/S2}
- **GIVEN** a loop row stored with no outcome
- **WHEN** the store reads the repository's live loops
- **THEN** the loop reads as `running` and is listed live, and its row still holds no outcome

### Requirement: `coding-loop/FR-301` - a running loop renews its lease, and a reaped loop's late writes are refused

Each lease SHALL carry its holder (host, boot id and process id), an
epoch, the time it was last renewed and the time it expires. Taking a
lease SHALL set a new holder at epoch 1, and resuming a `waiting` loop
SHALL set a new holder and raise the epoch by one. While a loop is `running`, a process linked to its
runner SHALL renew its leases every 30 seconds, moving their expiry to
`loop: [stale_after:]` (default 300 seconds) ahead. A `waiting` loop's
leases SHALL have no expiry. At each tick the watch SHALL reap each
`running` loop whose lease expired or whose owner is not alive,
whichever comes first. Reaping SHALL:
- stop the loop's unit;
- finish the loop `failed` with an `orphaned` event naming the holder,
  the last renewal and the reason `lease lapsed`, and keep and fault no
  run itself: the pass of `coding-loop/FR-381` then keeps each running
  run's worktree diff under its ref and parks it on the orphan ask the
  watch answers once, and faults only a run it cannot park;
- give the loop's leases back.

Every write a runner makes to its loop, its runs or its leases SHALL
carry the epoch the runner took. A write by a loop that no longer holds
every key of its changes, or holds one at another epoch, SHALL change
nothing, SHALL record a `fenced` event naming the loop, its epoch, and
the loop and epoch that hold the key, and SHALL fail the write; the
runner SHALL stop on it without further writes.

#### Scenario: a renewed lease is not reaped {#coding-loop/FR-301/S1}
- **GIVEN** loop A running for 900 seconds, its lease renewed 20 seconds ago
- **WHEN** the watch ticks
- **THEN** A is still running and holds its change

#### Scenario: a lapsed lease is reaped while its process id lives {#coding-loop/FR-301/S2}
- **GIVEN** a running loop whose owner's process id is alive and whose lease expired 100 seconds ago, with a run holding an uncommitted diff
- **WHEN** the watch ticks
- **THEN** the loop is finished `failed` with an `orphaned` event naming its holder, last renewal and `lease lapsed`, the run is `waiting` on the orphan ask with its diff under its ref, and the change has no lease

#### Scenario: a reaped loop's late write is refused {#coding-loop/FR-301/S3}
- **GIVEN** loop A reaped from change C, loop B holding C at epoch 1, and A's runner still running with epoch 1
- **WHEN** A's runner moves its run to `converged`
- **THEN** the write fails as fenced, the run and B are unchanged, one `fenced` event names A at epoch 1 and B at epoch 1, and A's runner exits

#### Scenario: a parked loop does not lapse {#coding-loop/FR-301/S4}
- **GIVEN** loop A `waiting` on change C for two days, its runner gone
- **WHEN** the watch ticks
- **THEN** A is `waiting`, still holds C, and no `orphaned` event names it

### Requirement: `coding-loop/FR-302` - a change that keeps failing waits longer before its next loop

After a loop of a change finishes `failed` and the change is handed back
(`coding-loop/FR-609`), the watch SHALL NOT start another loop of that
change before 10 seconds times 2 to the power of n minus 1 have passed
since that finish, where n is the number of the change's loops in a row,
newest first, that finished `failed`; the wait SHALL be capped at 5
minutes. The restarts of `coding-loop/FR-273` and `coding-loop/FR-325`
keep their own pace. A loop of the change that finishes any
other way SHALL end the row. `status` SHALL show a backing-off change
with the time its next loop may start. A person's `mix lagrange.loop
run` SHALL NOT wait: it SHALL start the loop and print the backoff it
skipped.

#### Scenario: the wait doubles with each failure {#coding-loop/FR-302/S1}
- **GIVEN** change C whose last three loops finished `failed`, the newest 30 seconds ago, and is handed back
- **WHEN** the watch ticks, and ticks again 11 seconds later
- **THEN** the first tick starts no loop of C and `status` shows C backing off for 10 more seconds, and the second tick starts one

#### Scenario: the wait is capped at five minutes {#coding-loop/FR-302/S2}
- **GIVEN** change C whose last ten loops finished `failed`, the newest 301 seconds ago, and is handed back
- **WHEN** the watch ticks
- **THEN** a loop of C starts

#### Scenario: a person's run does not wait {#coding-loop/FR-302/S3}
- **GIVEN** change C backing off for 200 more seconds
- **WHEN** a person runs `mix lagrange.loop run C`
- **THEN** a loop of C starts and the command prints the backoff it skipped

### Requirement: `coding-loop/FR-344` - a claim is refreshed while its holder lives, lapses without it on any host, and the watch reports it once

A holder SHALL refresh its claim on `refs/claims/<change>` while it is
alive: the watch on every tick for each claim it holds, a lane when it
runs `mix lagrange.loop claim CHANGE` for a change it already holds and
when it records a task with `mix gatehouse.openspec.task_commit`. A refresh
SHALL replace the ref under the same lease as a replacement
(`coding-loop/FR-241`) and SHALL keep the holder. A claim not refreshed
for `claim_lapse` (default 6 hours) SHALL count as none for every reader
on every host, in addition to the rule of `coding-loop/FR-241` for a
holder that is on the reader's host and gone. A claim whose holder name
begins with `freeze/` SHALL never lapse, by either rule. When the watch
reads a claim that lapsed, it SHALL open one inbox item addressed to the
orchestrator naming the change, the holder, its host and the time of the
last refresh, and SHALL NOT open a second item for the same claim.

#### Scenario: a claim of another host that was not refreshed lapses {#coding-loop/FR-344/S1}
- **GIVEN** an approved change C, prioritized, claimed seven hours ago by `lane/old` on host `laptop` whose worktree the watch's host cannot see, with no refresh since
- **WHEN** the watch ticks
- **THEN** it starts C's loop, and exactly one orchestrator inbox item names C, `lane/old`, `laptop` and the time of the last refresh; a second tick opens no second item

#### Scenario: a refreshed claim holds {#coding-loop/FR-344/S2}
- **GIVEN** a claim on C by `lane/live` on another host made seven hours ago and refreshed 20 minutes ago by `mix lagrange.loop claim C`
- **WHEN** the watch ticks
- **THEN** it starts no loop of C and `status` names `lane/live` as the holder, and no inbox item is opened

#### Scenario: a freeze never lapses {#coding-loop/FR-344/S3}
- **GIVEN** a claim on C by `freeze/foundations` made 30 days ago, never refreshed, on this host with no such checkout, and another on D on another host
- **WHEN** the watch ticks and a lane runs `mix lagrange.loop claim C`
- **THEN** C and D stay claimed by the freeze, the lane's claim is refused naming the freeze, and no inbox item is opened

#### Scenario: the watch and a task commit refresh {#coding-loop/FR-344/S4}
- **GIVEN** the watch's claim on C made two hours ago, and a claim by `lane/x` on D made two hours ago
- **WHEN** the watch ticks, and `mix gatehouse.openspec.task_commit D 1.1` runs in the checkout of `lane/x`
- **THEN** both refs name a time within the last minute, and their holders are unchanged

### Requirement: `coding-loop/FR-345` - `release` drops several claims or all of one holder's

`mix lagrange.loop release [--force] CHANGE...` SHALL drop the claim on
each named change as `release CHANGE` does for one (`coding-loop/FR-241`),
go on past a change whose release fails, print one line per change and
exit non-zero when any failed. `mix lagrange.loop release --holder NAME`
SHALL drop every claim whose holder is exactly NAME, whoever runs it,
naming each change and the holder it dropped, and SHALL drop none when no
claim names NAME. A claim held by a name that begins with `freeze/` SHALL
be dropped only by `--holder` with that exact name, never by `--force`
with a change list alone.

#### Scenario: several changes in one call {#coding-loop/FR-345/S1}
- **GIVEN** claims on A and B by `lane/old` and on C by `lane/live`
- **WHEN** `mix lagrange.loop release --force A B C D` runs
- **THEN** A, B and C are dropped each with its holder named, D prints that it is not claimed, and the exit is zero

#### Scenario: all claims of one holder {#coding-loop/FR-345/S2}
- **GIVEN** 40 claims by `lane/old` and 2 by `lane/live`
- **WHEN** `mix lagrange.loop release --holder lane/old` runs, and then `release --holder lane/none`
- **THEN** the first drops exactly the 40 and names each, the 2 remain, and the second drops nothing and says no claim names `lane/none`

#### Scenario: a freeze needs its exact name {#coding-loop/FR-345/S3}
- **GIVEN** a claim on A by `freeze/foundations`
- **WHEN** `mix lagrange.loop release --force A` runs, and then `release --holder freeze/foundations`
- **THEN** the first refuses naming the freeze and drops nothing and exits non-zero; the second drops it

#### Scenario: one remote failure does not stop the rest {#coding-loop/FR-345/S4}
- **GIVEN** claims on A and B, and a remote that rejects the deletion of A only
- **WHEN** `mix lagrange.loop release --force A B` runs
- **THEN** B is dropped, A is reported as not dropped, and the exit is non-zero

### Requirement: `coding-loop/FR-717` - a same-ask hold lifts when its runs no longer wait

At each tick the watch SHALL re-read every active hold that the same-ask
rule placed, counting the runs of the hold's change and ask shape that
still wait. A run SHALL count as waiting only while its state is
`waiting` and its ask has no decision; a failed, stalled, withdrawn,
converged or answered run SHALL NOT count. When fewer than 3 runs still
wait, the watch SHALL lift the hold with `lifted_by: watch`, close its
`same_ask` item and log the counts it read, with no `resume` command.

#### Scenario: a hold whose runs ended lifts at the next tick {#coding-loop/FR-717/S1}
- **GIVEN** change `151` held by the same-ask rule over three runs, of which one has failed, one has stalled and one is `waiting` with its ask decided
- **WHEN** the watch ticks
- **THEN** the hold is lifted by `watch`, the `same_ask` item is closed, and the log names 0 runs still waiting

#### Scenario: a hold with three waiting runs stays {#coding-loop/FR-717/S2}
- **GIVEN** a same-ask hold whose ask shape has three `waiting` runs with no decision
- **WHEN** the watch ticks
- **THEN** the hold stays

### Requirement: `coding-loop/FR-718` - a loop failed on the host restarts once the steward reads the host healthy

A loop that ended `failed` with a last error of class `env` (the agent
CLI or a declared tool missing, a preflight exit 75), `load` (the load
per core over `load_per_core` at the failure) or `harness` SHALL be
started again from its branch at the first steward pass whose host check
is green: the agent CLI answers its version, the 5-minute load per core
has stayed under `load_per_core` for 10 minutes, and the check host
answers. The restart SHALL count against `failed_retries`; past it the
loop SHALL be parked with one orchestrator item. A restart SHALL NOT
happen while the host check is red, and a loop failed on any other class
SHALL NOT be restarted by this rule.

#### Scenario: a missing agent CLI waits for the CLI {#coding-loop/FR-718/S1}
- **GIVEN** change `208` whose loop failed with "agent CLI not found on PATH"
- **WHEN** the steward passes with the CLI missing, and then with the CLI answering its version and a calm load
- **THEN** the first pass starts nothing and the second starts `208` from its branch, counted as retry 1

#### Scenario: an overload failure waits for a calm host {#coding-loop/FR-718/S2}
- **GIVEN** change `195` whose loop failed while the load per core was 2.4 over a `load_per_core` of 2.0
- **WHEN** the steward passes after 5 calm minutes and again after 10
- **THEN** only the second pass restarts `195`

#### Scenario: a merits failure is not restarted {#coding-loop/FR-718/S3}
- **GIVEN** a loop failed on a crash of class `change` and a green host check
- **WHEN** the steward passes
- **THEN** the loop is not restarted by this rule

### Requirement: `coding-loop/FR-2063` - every inbox line leads with the id to act on

Each line `mix lagrange.loop inbox` prints SHALL start with the short id that acts on it: the run's id, which `answer` takes, for an ask of a run, else the item's id, which `decide` takes. A loop id SHALL appear only after the label `loop`.

#### Scenario: an ask line's first field answers the run {#coding-loop/FR-2063/S1}
- **GIVEN** one waiting run with an ask, and its loop of another id
- **WHEN** `mix lagrange.loop inbox` runs and `mix lagrange.loop answer FIRST_FIELD "go on"` runs with the first field of its line
- **THEN** the answer is recorded on that run, and the loop id appears on no line except after `loop`

### Requirement: `coding-loop/FR-2064` - the watch's blockers are never cut

The watch SHALL write one journal line per waiting change naming every blocker, and SHALL split a line longer than the journal's line limit at a blocker boundary into continuation lines that together name every blocker.

#### Scenario: forty blockers all reach the journal {#coding-loop/FR-2064/S1}
- **GIVEN** a waiting change blocked by forty changes whose names together pass the line limit
- **WHEN** a watch tick logs the waiting changes
- **THEN** every line is under the limit, and the lines of that change name all forty blockers

### Requirement: `coding-loop/FR-2065` - `resume` takes a reason

Every form of `mix lagrange.loop resume` SHALL accept `--reason TEXT` and record it on the hold's lift, and `status` SHALL print it beside the lift.

#### Scenario: a change resumed with a reason shows it {#coding-loop/FR-2065/S1}
- **GIVEN** a change held by `pause --change C`
- **WHEN** `mix lagrange.loop resume --change C --reason "host moved to 178"` runs, then `status`
- **THEN** the hold is lifted and `status` shows the lift with "host moved to 178"

### Requirement: `coding-loop/FR-2128` - a checkout on a host whose mix is lagrange-mix is prepared without a mix command

When the `mix` a checkout's preparation would run resolves, through its links, to `lagrange-mix` (`coding-loop/FR-1919`), the preparation SHALL run no build: no `compile`, no `gatehouse.githooks`, none of the product's `prepare:` steps and no ready check (`coding-loop/FR-832`). It SHALL run `deps.get` alone, with the toolchain's mix (`coding-loop/FR-2236`), never the shim, offline first as `coding-loop/FR-448` says, so the checkout's `deps/` holds every dependency its `mix.lock` locks, a git dependency the seed lacks among them. A failed `deps.get` there SHALL be logged and SHALL NOT fail the preparation, since the seat builds. It SHALL be `:ok` and SHALL record its `prepared` event (`coding-loop/FR-451`) with `remote: true`. The seat that runs a later command SHALL refresh its own deps for that command's `mix.lock` (`deployment/FR-1619`). On a host whose `mix` is any other executable, the preparation SHALL run its steps and the ready check as before, and SHALL record `remote: false`. The test SHALL be the one `Lagrange.Loop.Gate` uses for its bundle route (`coding-loop/FR-764/S4`).

#### Scenario: a shim host prepares a checkout with deps.get alone {#coding-loop/FR-2128/S1}
- **GIVEN** a repository and a `mix` that is a link to a file named `lagrange-mix`
- **WHEN** a worktree is created and prepared with a stubbed mix runner
- **THEN** the runner gets `deps.get` alone, through the toolchain's mix, the result is `:ok`, and one `prepared` event holds `remote: true` and the wall of `deps.get` alone

#### Scenario: a shim host fetches a dependency its seed lacks and never fails on it {#coding-loop/FR-2128/S3}
- **GIVEN** a `mix` that is a link to `lagrange-mix` and a stubbed `deps.get` whose offline and online exits vary by row
- **WHEN** a checkout is prepared with and without a whole seed
- **THEN** with a seed one offline `deps.get` runs and an offline failure runs one online, without one only the online runs, the event records the hit or the miss, and every row is `:ok`

#### Scenario: a building host prepares and checks the checkout as before {#coding-loop/FR-2128/S2}
- **GIVEN** the same repository and a `mix` that is a link to a file named `mix-1.20`
- **WHEN** a worktree is created and prepared with the same runner
- **THEN** the runner gets `deps.get`, `compile`, `gatehouse.githooks` and `deps.loadpaths --no-compile` in that order, and the event holds `remote: false`

### Requirement: `coding-loop/FR-2129` - each preparation records the wall of each of its steps

The `prepared` event of `coding-loop/FR-451` SHALL hold `steps_ms`: for each mix command the preparation ran, its arguments joined by a space, mapped to its wall time in milliseconds, including a step that failed. The report SHALL hold `steps_median_ms`, each step's median wall (nearest rank) over the events that ran it, and `remote`, the count of events with `remote: true`. The CLI SHALL print `steps: median STEP S s, ...` in step-name order when any event holds a step, and `without a mix command: N`.

#### Scenario: a preparation records the wall of each step {#coding-loop/FR-2129/S1}
- **GIVEN** a mix runner and clock where `compile` takes 500 s and each other step 10 s
- **WHEN** a checkout is prepared on a building host
- **THEN** the event holds wall 520 s and `steps_ms` of `deps.get` 10 s, `compile` 500 s and `gatehouse.githooks` 10 s

#### Scenario: the report prints each step's median {#coding-loop/FR-2129/S2}
- **GIVEN** four events with `deps.get` at 10, 20, 30 and 40 s and `compile` at 90, 180, 270 and 360 s, and one event with `remote: true` and no steps
- **WHEN** `prepared --days 1` runs
- **THEN** the report holds `compile` 180 s and `deps.get` 20 s and `remote` 1, and the CLI prints `steps: median compile 180.0 s, deps.get 20.0 s` and `without a mix command: 1`

### Requirement: `coding-loop/FR-2130` - the loop's own VM on a seat's build takes no build lock

The `lagrange-mix` shim SHALL start every `mix lagrange.loop` it runs here on the build a seat compiled for the tree (`coding-loop/FR-1919`) as `mix do deps.loadpaths --no-deps-check --no-compile + ARGS`. That build was compiled for that tree and env, and its deps for that `mix.lock`, so no such VM SHALL run Mix's deps check, the step that takes the build lock every VM of the tree shares. This SHALL hold for every loop command, read-only or not, so `status`, `metrics` and `inbox` never wait on another VM's lock.

#### Scenario: every loop VM on a seat build loads its paths without a deps check {#coding-loop/FR-2130/S1}
- **GIVEN** a loop host whose mix is the shim and a seat that compiles the tree
- **WHEN** `mix lagrange.loop status` and then `mix lagrange.loop run --loop` run
- **THEN** each reaches the real mix as `do deps.loadpaths --no-deps-check --no-compile + lagrange.loop ...` on the seat's build, with `LAGRANGE_MIX_RUN=local-vm`

### Requirement: `coding-loop/FR-933` - a plan landing reaches the mirror as a code landing does

Under `loop: [push: true]` with a base of `main`, a plan run that lands
its plan SHALL push the merged `main` to the mirror by the same path and
lease a code landing uses, and its `plan_landed` event SHALL record
`pushed`. Without `push: true` the plan SHALL land on the local base only.

#### Scenario: under push the plan reaches the mirror {#coding-loop/FR-933/S1}
- **GIVEN** a loop clone of a mirror under `push: true` and an approved change without a plan under `plan_approval: :auto`
- **WHEN** its plan run converges and lands
- **THEN** the mirror's `main` and the clone's `main` are the landing's merge and `plan_landed` records `pushed: true`

#### Scenario: without push the plan lands locally {#coding-loop/FR-933/S2}
- **GIVEN** the same clone without `push: true`
- **WHEN** its plan run converges and lands
- **THEN** the clone's `main` is the landing's merge, the mirror's `main` is unchanged and `plan_landed` records `pushed: false`

### Requirement: `coding-loop/FR-10305` - the plugin registers an orchestrator client on the client's own machine

The gatehouse-openspec plugin SHALL mark a session an orchestrator client
when the session loads the `lagrange-orchestrator` skill (a `PostToolUse`
of the Skill tool naming it, with or without the plugin's prefix) or
starts as the plugin's `lagrange-orchestrator` agent (a `SessionStart`
whose agent names it), by writing the session's client file
`gatehouse/orchestrator-client-<session>` under the git common directory
of the session's working directory, holding the time of registration, as
`brief --orchestrator` does (`coding-loop/FR-198`). The mark SHALL not
depend on where `brief` runs, on the hand-off settings file or on any
setting; a client file already there SHALL be kept. Any other tool call or
session SHALL write nothing, and the hook SHALL never stop a tool call.

#### Scenario: loading the skill or starting as the agent registers the session {#coding-loop/FR-10305/S1}
- **GIVEN** a checkout with no hand-off settings file and no client file
- **WHEN** one session loads `lagrange-reviewer` and runs a Bash call, a second loads `gatehouse-openspec:lagrange-orchestrator`, a third loads `lagrange-orchestrator`, and a fourth starts with agent `gatehouse-openspec:lagrange-orchestrator`
- **THEN** the first has no client file, each other one has a client file holding an ISO 8601 time, every run emits nothing and exits 0, and the Stop hook blocks the second's asleep stop with the inbox wait (`coding-loop/FR-756`)

### Requirement: `coding-loop/FR-10306` - every compaction of an orchestrator client re-orients it

On every `SessionStart` of source `compact` in an orchestrator client
session, with no setting needed, the plugin's hook SHALL add as
additional context the instruction to, before anything else: load the
`lagrange-orchestrator` skill again with the Skill tool; run `brief
--orchestrator` before any other loop call, through the loop host's MCP
server (`lagrange-loop`) or over ssh where the loop runs on a host; start
the inbox wait `inbox --for orchestrator --wait 600` in the background;
and read the memory index (`MEMORY.md`) and follow its hard rules. The
context SHALL come at each compaction, not once per session. With
`on_compaction: true` the hand-off trigger of `coding-loop/FR-198` SHALL
follow it in the same context. Any other session, and any other source,
SHALL get none.

#### Scenario: every compaction of a client re-orients it, with no setting {#coding-loop/FR-10306/S1}
- **GIVEN** a session registered by `coding-loop/FR-10305` and no hand-off settings file
- **WHEN** it is compacted twice, an unregistered session is compacted, the registered one starts with source `startup`, and then, with `on_compaction: true` exported, it is compacted again
- **THEN** each of its two compactions emits context naming the Skill tool, `brief --orchestrator` before any other loop call, the MCP server or ssh, `inbox --for orchestrator --wait 600` and `MEMORY.md`, and no `handoff`; the other two runs emit nothing; and the last compaction emits the re-orientation and `handoff --reason compaction`

### Requirement: `coding-loop/FR-10307` - a product's operator install enables the plugin and reaches the loop host

`mix gatehouse.openspec.skills --role operator` at project scope SHALL,
for the `claude` agent, enable the plugin `gatehouse-openspec@gatehouse`
at local scope, as the entry `enabledPlugins` of
`.claude/settings.local.json`, recorded, checked and uninstalled like its
other targets, keeping the file's other keys. When the estate located
from the checkout (`deployment/FR-492`) names a host for the checkout's
repository and the estate was not found as the host copy, the
`lagrange-loop` MCP entry of each agent SHALL run `ssh
LOOP_OWNER@ADDRESS 'cd ~/loops/REPO && mix lagrange.loop mcp'`, whether
or not the loop loads locally; otherwise it SHALL stay `mix lagrange.loop
mcp`, written only where the loop loads. The role `loop` SHALL write
neither.

#### Scenario: Claude Code gets the plugin enabled at local scope {#coding-loop/FR-10307/S1}
- **GIVEN** a checkout whose `.claude/settings.local.json` holds only `permissions`
- **WHEN** the operator role installs, checks and uninstalls for `claude`, then the loop role installs for `claude` and `codex` and the operator role for `codex` alone
- **THEN** the install adds `enabledPlugins` with `gatehouse-openspec@gatehouse` true beside `permissions`, the check reports nothing, the uninstall leaves only `permissions`, and the last two runs write no settings file

#### Scenario: a loop host's MCP entry runs the server there over ssh {#coding-loop/FR-10307/S2}
- **GIVEN** the loop host `gate@10.0.0.7` with checkout `~/loops/shop` and no local loop
- **WHEN** the operator role installs for `claude` and `codex`
- **THEN** `.mcp.json` holds `lagrange-loop` as `ssh` with the args `gate@10.0.0.7` and `cd ~/loops/shop && mix lagrange.loop mcp`, and `.codex/config.toml` holds the same command and args

#### Scenario: the estate names the loop host of this checkout's repository {#coding-loop/FR-10307/S3}
- **GIVEN** an estate whose repository `shop` is on host `loop` (owner `gate`, address `10.0.0.7`) and whose repository `lib` has no host
- **WHEN** the loop host is asked for `shop` found by the pointer or the environment, for `shop` found as the host copy, for `lib`, for no repository, for no estate and for an unreadable one
- **THEN** the first two answer `gate@10.0.0.7` and `~/loops/shop`, and every other answers none

### Requirement: `coding-loop/FR-577` - an audit finding on the base starts the dependency refresh at once

Within one tick of a `deps_base_finding` event or a red `deps.audit` on a
served repository's base, the watch SHALL start that repository's
dependency refresh for the package, once per package and advisory, besides
the refresh's schedule. Every repository the watch serves SHALL be
refreshed on its schedule without an ask. A refresh lane that goes green
SHALL go to landing as any lane, and a red one SHALL open one inbox item
keyed by package and version.

#### Scenario: a finding starts one refresh {#coding-loop/FR-577/S1}
- **GIVEN** a served repository and two `deps_base_finding` events for `idna` and the same advisory, from two lanes
- **WHEN** the watch ticks twice
- **THEN** one refresh for `idna` starts in the first tick and the second tick starts none

### Requirement: `coding-loop/FR-10243` - the watch alerts once on settings it cannot read

The first watch tick that reads settings of the base the running code refuses SHALL open one item addressed to the
orchestrator, keyed `settings-unreadable:<repo>`, whose reason names the base's commit and the refusal, which
wakes the orchestrator's `Inbox.wait`; later ticks SHALL revise that item, not open another. The item SHALL
close on the first tick that reads the base's settings.

#### Scenario: one item until a readable tree lands {#coding-loop/FR-10243/S1}
- **GIVEN** a product whose `loop:` sets the reviewer on the coder's model
- **WHEN** the watch ticks twice, then a commit drops the reviewer and it ticks again
- **THEN** after the two ticks one item `settings-unreadable:<repo>` for the orchestrator names the commit and
  "both run on opus", and after the third tick none is open

### Requirement: `coding-loop/FR-473` - a rehearsal runs on the loop host and returns its record

`mix lagrange.loop rehearse CHANGE --on HOST` SHALL push the lane branch to
HOST, run the rehearsal there through the `loop_host` role file
`lagrange-rehearse` with the loop's signed-in CLI, and bring `rehearsal.txt`
back as one commit on the lane. It SHALL push no ref other than the lane
branch, and SHALL exit with the rehearsal's status.

#### Scenario: a lane rehearsed on the host {#coding-loop/FR-473/S1}
- **GIVEN** a lane with a change that has no `rehearsal.txt`, and a host whose CLI is signed in
- **WHEN** the command runs with `--on HOST`
- **THEN** the lane gains one commit holding `rehearsal.txt` and the host holds no ref changed beyond the lane

#### Scenario: main stays put {#coding-loop/FR-473/S2}
- **GIVEN** a rehearsal on the host
- **WHEN** it ends, converged or not
- **THEN** the host mirror's main is unchanged

### Requirement: `coding-loop/FR-474` - a local rehearsal checks its preconditions first

Before it makes a worktree or a scratch repository, a local `mix
lagrange.loop rehearse` SHALL check that the agent CLI is signed in and
that the rehearsal database has the schema the loop needs, within one
second. On failure it SHALL exit non-zero naming the cause and `--on HOST`
as the way out, and SHALL start nothing.

#### Scenario: signed out {#coding-loop/FR-474/S1}
- **GIVEN** a CLI that reports it is not signed in
- **WHEN** a local rehearsal starts
- **THEN** it exits non-zero within one second naming the sign-in and `--on HOST`, with no scratch repository made

#### Scenario: unmigrated database {#coding-loop/FR-474/S2}
- **GIVEN** a signed-in CLI and a rehearsal database missing a column of `items`
- **WHEN** a local rehearsal starts
- **THEN** it exits non-zero naming the missing column and `--on HOST`, with no scratch repository made

### Requirement: `coding-loop/FR-869` - the commands the coder's prompt orders run in the rehearsal's scratch repository

The scratch repository of `mix lagrange.loop rehearse` SHALL be a Mix project with no dependencies in which every `mix` command the coder's system prompt orders exits 0, and in which a build directory Mix writes is ignored by git.

#### Scenario: the ordered commands run {#coding-loop/FR-869/S1}
- **GIVEN** a rehearsal whose coder writes an unformatted `lib/a.ex`
- **WHEN** it runs each `mix` command the coder's system prompt orders, in the checkout it was started in
- **THEN** each exits 0, `lib/a.ex` is formatted, and the rehearsal converges

#### Scenario: a build stays out of the diff {#coding-loop/FR-869/S2}
- **GIVEN** a rehearsal whose coder writes `lib/a.ex`
- **WHEN** it runs `mix compile` in the checkout it was started in
- **THEN** it exits 0 and `lib/a.ex` is the only changed path git reports

### Requirement: `coding-loop/FR-12243` - an environment fault at the commit is retried as one at the check

When the runner's commit is refused by the environment (`harness`, `slot`, `not_ready` or `build_race`), the runner SHALL make the commit again under the rule and the bound of the turn's check (`coding-loop/FR-1943`), recording a `harness_retry` event for each try and no ask. A refusal past the retries SHALL park the run with kind `harness` and one ask that names the retries and one cause.

#### Scenario: a fault that clears {#coding-loop/FR-12243/S1}
- **GIVEN** a `pre-commit` hook that refuses twice because the worktree's dependencies are not ready, then passes
- **WHEN** the runner commits the task
- **THEN** the task converges with two `harness_retry` events and no park

#### Scenario: a fault that stays {#coding-loop/FR-12243/S2}
- **GIVEN** a `pre-commit` hook that always refuses for that cause
- **WHEN** the runner commits the task
- **THEN** the run parks with kind `harness`, two `harness_retry` events and an ask that ends with `retried 2 times; cause: slot`

### Requirement: `coding-loop/FR-10472` - a machine park resumes in a live loop and asks once its tries are spent

The watch SHALL resume a run parked with kind `harness` that no restart of its change reaches, because its loop lives or its change also waits on another ask, by recording the answer `resume` as `rule:machine` after the backoff and within the tries of `coding-loop/FR-10465`. A `harness` park SHALL open no inbox item before its tries are spent; then the item `machine:CAUSE` SHALL name it.

#### Scenario: a park in a live loop {#coding-loop/FR-10472/S1}
- **GIVEN** a live loop with a run parked with kind `harness`
- **WHEN** the watch ticks at once, 16 minutes later, and again after two such tries
- **THEN** the first tick records nothing, the second records `resume` by `rule:machine`, and the last opens one orchestrator item `machine:harness`

#### Scenario: a park beside an agent's ask {#coding-loop/FR-10472/S2}
- **GIVEN** a change with one run parked with kind `harness` and one on an agent's ask
- **WHEN** the watch ticks 16 minutes later
- **THEN** the `harness` run is resumed and the agent's ask waits

### Requirement: `coding-loop/FR-10473` - a slot waited for is not free, and a live loop takes its own answers

The watch SHALL count a slot that a started loop, a started answer or a waiting repair of main still waits for as taken, and SHALL start no code loop, no answer and no repair of main while the pool has no free slot. The wait reason SHALL name the count of waiting starts. The recorded answer of a run whose loop lives SHALL be taken by that loop between its tasks, in the slot it holds.

#### Scenario: a started loop still waits for the slot {#coding-loop/FR-10473/S1}
- **GIVEN** a pool of 2 slots, one held and one waited for by a live loop
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts and the reason ends with `1 due to a waiting start`

#### Scenario: a recorded answer {#coding-loop/FR-10473/S2}
- **GIVEN** a recorded answer of an ended loop's run and a startable change
- **WHEN** the watch ticks with a full pool, then with one free slot
- **THEN** the first tick starts nothing and the second starts the answer and not the change

#### Scenario: a repair of main {#coding-loop/FR-10473/S3}
- **GIVEN** a red main and a full pool
- **WHEN** the watch ticks, a slot is returned, and the watch ticks again
- **THEN** the repair's item says it waits for a slot, then the repair starts and no change does

#### Scenario: an answer for a run of a living loop {#coding-loop/FR-10473/S4}
- **GIVEN** a loop in a pool of one slot whose first task is parked and answered while its second runs
- **WHEN** the second task ends
- **THEN** the loop resumes the first task in its slot, both converge, and no `slot_waiting` event is recorded

### Requirement: `coding-loop/FR-10474` - a wait for the lander or a slot is not a hung turn

A live run unit whose loop's newest event is its wait for the lander or for a slot SHALL be excused as one under a `load:` hold is, up to the silence bound of `coding-loop/FR-1993`. A live run unit whose branch stands in the repository's land queue under a live owner, while a live lander works on another branch, SHALL be left alone whatever its newest event and however long it is silent.

#### Scenario: a task in the land queue {#coding-loop/FR-10474/S1}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose newest event is `task_land_queued`
- **WHEN** the watch ticks, `task_landed` is recorded, and the watch ticks again
- **THEN** the loop is left alone by the first tick and ended by the second

#### Scenario: a change behind another landing {#coding-loop/FR-10474/S2}
- **GIVEN** a live run silent past `limit_wait` and the silence bound, with no agent process, whose branch is in the land queue while a live lander works on another branch
- **WHEN** the watch ticks, the lander turns to the run's own branch, and the watch ticks again
- **THEN** the loop is left alone by the first tick and ended by the second

### Requirement: `coding-loop/FR-10475` - an unbuilt native dependency is compiled once before a worktree is refused

When the readiness check of `coding-loop/FR-833` finds a native dependency without its built library, it SHALL run that finding's own fix once in the worktree, check again, and refuse only what is left.

#### Scenario: the compile mends it {#coding-loop/FR-10475/S1}
- **GIVEN** a worktree whose native dependency has no shared object, and a compile that builds it
- **WHEN** the worktree is checked
- **THEN** the compile runs once and the worktree is ready

#### Scenario: the compile does not mend it {#coding-loop/FR-10475/S2}
- **GIVEN** the same worktree and a compile that builds nothing
- **WHEN** the worktree is checked
- **THEN** the compile runs once and the worktree is refused as `not_ready`, naming the dependency

### Requirement: `coding-loop/FR-10465` - the watch retries a machine park with backoff and folds spent ones by cause

A run parked with a machine kind SHALL be retried by the watch once `machine_backoff_minutes` times two to the power of the task's tries passed since the park, whatever the steward's policy, as well as on a moved base (`coding-loop/FR-795`), up to `machine_retries` tries of the task (loop `health:` config, default 2 and 15). A park on a seat, build-root or load fault (`not_ready`, `build_race`, `unreachable`, `seat_output`, `load_red`) SHALL have the kind `harness`. Past its tries, the watch SHALL keep one orchestrator item `machine:CAUSE` per cause naming every such run, close each such run's own fold item, and close the item once no run of its cause is spent.

#### Scenario: a park past its backoff is retried on an unmoved base {#coding-loop/FR-10465/S1}
- **GIVEN** a change held by one `harness` park on an unmoved base
- **WHEN** the watch ticks at once and again 16 minutes later
- **THEN** the first tick starts nothing and the second withdraws the run "retried after its backoff" and starts the change

#### Scenario: spent retries become one item per cause {#coding-loop/FR-10465/S2}
- **GIVEN** a change whose task 1.1 was retried twice and whose newest loop parked tasks 1.1 and 2.1 with `harness`
- **WHEN** the watch ticks twice
- **THEN** one open item `machine:harness` addressed to the orchestrator names both runs, no fold item stays open, and the change's line names the item

### Requirement: `coding-loop/FR-10466` - the watch withdraws an orphan run of an ended loop

A waiting run with no ask and no hold whose loop has an outcome and finished over 30 minutes before the tick (a parked `waiting` loop, which has no finish time: started) SHALL be withdrawn and its change SHALL start again from its newest loop's branch. The brief's waiting section SHALL count such runs.

#### Scenario: an orphan is withdrawn and counted {#coding-loop/FR-10466/S1}
- **GIVEN** a run waiting with no ask in a loop that ended `waiting`
- **WHEN** the brief is read and the watch ticks 31 minutes later
- **THEN** the brief reads "orphans: 1 waiting run(s)", the run is withdrawn and the change starts

### Requirement: `coding-loop/FR-10467` - a waiting run's change holds no lock

A change whose run waits on an ask or a hold, whose loop was not stopped and that no live loop runs SHALL hold no claim and no lock of the watch; its next start SHALL claim its locks again.

#### Scenario: a waiting change does not block a change on its paths {#coding-loop/FR-10467/S1}
- **GIVEN** approved changes C and D on paths under `lib`, C's loop ended `waiting` with a run on an ask, and the watch's claim on C with the lock `path:lib`
- **WHEN** the watch ticks
- **THEN** D starts and the watch holds no claim on C

### Requirement: `coding-loop/FR-10468` - a delegated ask shape is a steward answer entry

Each open `delegate` ledger entry of a repository SHALL act in the steward's pass as an `answer` entry whose trigger is an `ask` row of that shape (the entry's key) and whose answer is the entry's text; a `done` entry SHALL answer nothing.

#### Scenario: a delegated shape is answered, another is not {#coding-loop/FR-10468/S1}
- **GIVEN** an open `delegate` entry for shape S and ask rows of shapes S and T
- **WHEN** the steward passes
- **THEN** it answers the S row with the entry's text and leaves the T row

### Requirement: `coding-loop/FR-10469` - a change hold is read again when its pins or cited files move

A run held on a change (`waits_on_change`) SHALL be withdrawn, so its coder reads its evidence again, once `mix.lock` or a file its evidence cites has a commit on the base at or after the hold, with the reason naming the moved path.

#### Scenario: a pin moves under a change hold {#coding-loop/FR-10469/S1}
- **GIVEN** a run held on `change:x` and a base that then commits `mix.lock`
- **WHEN** the watch ticks before and after the commit
- **THEN** the first tick keeps the run held and the second withdraws it "the hold change:x is read again: mix.lock moved on the base" and starts its change

### Requirement: `coding-loop/FR-10470` - a task whose last two coder turns edited nothing on one tree gets no third turn

Before a coder turn of a task, answered or not, the runner SHALL read the task's two newest events among its coder `turn` events and its `no_edit_twice` events. When both are `turn` events with `edited: false` and the same `tree`, the tree the turn started on, and the worktree holds that tree now, the runner SHALL start no turn: it SHALL record a `no_edit_twice` event and park the run on an ask that names the tree and each turn's session and closing-note line, for the person or the orchestrator to answer. An answer to that ask SHALL start the next turn, as the newest event is then the `no_edit_twice` one. Each coder `turn` event SHALL record `tree` and `note`, the first line of its closing note's `not_done`, `next` or `done`.

#### Scenario: the third turn on an unchanged tree waits on an ask {#coding-loop/FR-10470/S1}
- **GIVEN** a task whose check stays red and whose coder turns, each started by an answer, edit nothing
- **WHEN** the third turn would start
- **THEN** no turn starts, the run waits on an ask naming both earlier notes, and the answer to it starts one turn

#### Scenario: a turn that edits keeps the next turn {#coding-loop/FR-10470/S2}
- **GIVEN** the task of S1 whose second turn writes a file
- **WHEN** the next answer comes
- **THEN** the third turn starts

### Requirement: `coding-loop/FR-10454` - a landing drops the patches main already holds

Before it merges a branch, the lander SHALL drop each commit of the branch whose patch id the base already holds since the branch's first own commit, rebasing the branch on the base head even when it already descends from it. A branch that descends from the base head and holds no such commit SHALL NOT be rewritten.

#### Scenario: a branch that merged main and holds a copy lands one copy {#coding-loop/FR-10454/S1}
- **GIVEN** a loop branch with tasks 1.1 and 1.2 that merged main after main took a cherry-picked copy of 1.1
- **WHEN** the loop lands the branch
- **THEN** the commits main gains, merges aside, are 1.2 alone, and the original 1.1 is not an ancestor of the merge

#### Scenario: the queue's rebase step drops the copy and leaves a clean branch alone {#coding-loop/FR-10454/S2}
- **GIVEN** the same branch
- **WHEN** the land queue's rebase step runs on it, then runs again
- **THEN** the first run leaves 1.2 alone on the base head, and the second leaves HEAD unchanged

### Requirement: `coding-loop/FR-10455` - a repair-main review reads the repair's diff

The review of a change named `repair-main-SHORT-N` SHALL diff from the red main commit SHORT names to the branch, not from the loop's start point. Another change, or a SHORT the checkout does not hold, SHALL keep the start point.

#### Scenario: a repair started past a stale green is reviewed on its own files {#coding-loop/FR-10455/S1}
- **GIVEN** `origin/green` behind main by a landing of `lib/landed_after_green.ex`, and the repair change of main's head on its `repair/` branch
- **WHEN** the coder writes `lib/fix.ex` and the change finishes
- **THEN** the reviewer's prompt names `lib/fix.ex` and does not name `lib/landed_after_green.ex`

### Requirement: `coding-loop/FR-10456` - each landed batch of tasks is reviewed

Each landing of converged tasks before a change's last task (`coding-loop/FR-10175`) SHALL get one review over the diff the landing merged. Each blocking finding SHALL become one repair run of the change, recorded `batch_repair`, whose commit lands with the change's next landing. A review with no blocking finding SHALL start nothing.

#### Scenario: a blocking finding on a landed batch runs a repair {#coding-loop/FR-10456/S1}
- **GIVEN** a change whose task 1.1 converges while task 1.2 waits on a person
- **WHEN** 1.1 lands and the reviewer blocks with a finding on `lib/c1.ex:1`
- **THEN** a `batch_reviewed` event names the landing's merge and the verdict `block`, the reviewer's prompt holds the batch's files only, and a repair run of the change converges with the finding in its prompt

### Requirement: `coding-loop/FR-12247` - every landing on main is reviewed once, after it lands

The watch SHALL keep the last reviewed commit of a repository's main and, when main moved past it, SHALL start one read-only review of the landings between them on the reviewer entry of the critical blast radius, whoever landed them. No landing SHALL wait on it. A landing whose own batch review gave a verdict (`coding-loop/FR-10456`) SHALL be left out, and landings during a review SHALL form the next range. The review SHALL start only with room on the host and at most once in 24 hours, a range with nothing to review not counted. Generated files the repository declares and resource snapshots SHALL stay out of its prompt, and a range too large for one session SHALL be split by top library directory. Each blocking finding on money, stock, access or tenant isolation SHALL start a fix run of blast radius critical, or, when none starts, open an inbox item; every other blocking finding SHALL open an inbox item. One `train_reviewed` event SHALL hold the range, the model, the tokens, each finding with its place and what became of it, and what was not read.

#### Scenario: landings by hand get one review and each blocking finding an owner {#coding-loop/FR-12247/S1}
- **GIVEN** two commits pushed to main by hand since the last reviewed commit
- **WHEN** the watch ticks and the review reports a blocking money finding, another blocking finding and a note
- **THEN** one session read both landings, the money finding is a task of one fix run of blast radius critical, the other is one inbox item, the event names what became of all three, and the next tick starts nothing

#### Scenario: a landing its batch review covers is not read again {#coding-loop/FR-12247/S2}
- **GIVEN** a batch a running loop landed, then a landing by hand
- **WHEN** the watch ticks before and after the batch's own review
- **THEN** the first tick starts nothing, and the second starts a review of the landing by hand alone

#### Scenario: a large range is split and generated files stay out {#coding-loop/FR-12247/S3}
- **GIVEN** a landing that changes three library directories, too large for one session, and a file a `generated:` row names
- **WHEN** the review runs
- **THEN** each directory is in one session's prompt, the generated file is in none, and the event names the file whose diff was cut

#### Scenario: a review waits for room {#coding-loop/FR-12247/S4}
- **GIVEN** main moved and the host has no room for a session
- **WHEN** the watch ticks, then ticks again with room
- **THEN** the first tick starts no review and the second starts one over the same range

#### Scenario: the landings of a day get one review {#coding-loop/FR-12247/S5}
- **GIVEN** a review that ended and a later landing by hand
- **WHEN** the watch ticks within 24 hours of that review, then ticks again after them
- **THEN** the first tick starts no review, and the second starts one over every landing since the last reviewed commit

### Requirement: `coding-loop/FR-10185` - a gate on a remote seat holds no local share

While a loop's gate runs on a remote seat, the runner SHALL record the loop's
phase as `remote`, and as `gate` again when the run comes back to this host.
The watch SHALL count a loop in phase `remote` neither against the machine's
turn limit nor against its memory bound (`coding-loop/FR-724`), and its wait
line at the limit SHALL name them as `N gating on a remote seat`.

#### Scenario: remote gates leave room {#coding-loop/FR-10185/S1}
- **GIVEN** a turn limit of 12, a memory bound of 8, two loops in a turn and six whose gates run on a remote seat
- **WHEN** the watch ticks
- **THEN** it starts a loop and names no memory bound

### Requirement: `coding-loop/FR-10186` - a product change starts first

Among changes of one priority, the watch's start order (`coding-loop/FR-934`)
SHALL put a change whose `.openspec.yaml` `level` is `product` before a change
of any other level, ahead of the count of waiting work and the id.

#### Scenario: product before tooling at the limit {#coding-loop/FR-10186/S1}
- **GIVEN** two approved changes of priority 1, `a` of level `process` and `b` of level `product`, and a limit of one loop
- **WHEN** the watch decides
- **THEN** `b` starts and `a` waits on the limit

### Requirement: `coding-loop/FR-307` - a simulation of the loop bounds each incident's spend, parks, prompts and live loops

The loop's tests SHALL drive the watch, its loops and their runs with a
scripted coder through one scenario per loop incident. After every
watch tick a scenario SHALL fail when:
- a change has more than one live loop;
- the tokens the scripted coder reported since the scenario began
  exceed the scenario's stated bound;
- a change's runs parked more often than the scenario's park bound
  (one, unless the scenario states another);
- a prompt the scripted coder received is larger than the scenario's
  input cap.

A scenario MAY take a seed that places faults from a list of kinds at
ticks drawn from the seed; a failing seeded scenario SHALL print its
seed, and the same seed SHALL place the same faults at the same ticks.
A scenario MAY take its turns and world moves from a fixture of a
recorded incident's events.

#### Scenario: a plan storm over a stale local base {#coding-loop/FR-307/S1}
- **GIVEN** an approved change C without a plan under `plan_approval: :auto`, a loop clone whose local `main` lags the mirror's `green` by a commit that adds 1350 files, and a scripted planner whose plan is valid
- **WHEN** the watch ticks ten times
- **THEN** C has at most one live loop after every tick, its plan converges, no plan finding names a file of that commit, no prompt exceeds the scenario's input cap, and the coder reported fewer than 2 × `session_tokens` tokens

#### Scenario: the same failure repeated {#coding-loop/FR-307/S2}
- **GIVEN** change C whose task 1.1 fails the same check finding in every turn
- **WHEN** the watch ticks twenty times
- **THEN** C has at most one live loop after every tick, C is stopped by its stall or held by its spend breaker and no later tick starts another loop of it, and the coder reported at most `change_spend` × `session_tokens` plus one session's tokens

#### Scenario: the checker catches a second live loop {#coding-loop/FR-307/S3}
- **GIVEN** a scenario whose watch is replaced by one that starts every startable change on each tick, whether or not it is live
- **WHEN** the watch ticks twice
- **THEN** the scenario fails naming C and both loops

#### Scenario: the checker catches a park storm and an oversized prompt {#coding-loop/FR-307/S4}
- **GIVEN** a scenario with park bound 1 and input cap 50000 tokens, whose scripted coder parks task 1.1 on every turn and receives one prompt of 224000 tokens
- **WHEN** the watch ticks three times
- **THEN** the scenario fails naming C's second park, and a second run of it with the parks removed fails naming the prompt's size

#### Scenario: a seeded fault schedule {#coding-loop/FR-307/S5}
- **GIVEN** the world of S1 with a converging plan, the fault kinds the world supports, and seed 7
- **WHEN** the scenario runs twice with seed 7 and once with seed 8
- **THEN** both runs with seed 7 place the same faults at the same ticks, each run holds every invariant after every tick, and a run made to fail prints its seed

#### Scenario: the storm replayed from its events {#coding-loop/FR-307/S6}
- **GIVEN** a fixture of the plan storm's events (kinds, order, changes, token figures and finding counts, texts and paths replaced) and a world whose scripted turns and base moves are generated from it
- **WHEN** the watch ticks until the fixture is spent or twenty ticks pass
- **THEN** every invariant holds after every tick, and the coder reported fewer than 2 × `session_tokens` tokens where the fixture records more than 40 × `session_tokens`

### Requirement: `coding-loop/FR-10158` - a landed commit carrying an open task starts the run on it

`mix lagrange.loop run CHANGE` SHALL NOT refuse CHANGE because a commit on `origin/main` carries one of its open tasks
(`coding-loop/FR-10011`, `coding-loop/FR-10024`). The run SHALL start, and the prompt of each of its coder turns SHALL
name, under its notes, each such commit by its short sha, its subject and its task ids, and SHALL tell the coder to
finish that task on top of it, or to tick it with its records when its work is complete, and not to redo it.
`mix gatehouse.lane.new --change` keeps the refusal of `coding-loop/FR-10011`.

#### Scenario: a partial commit on main gives a note, not a refusal {#coding-loop/FR-10158/S1}
- **GIVEN** `main` holds a commit changing `lib/a.ex`, subject ending `(partial)`, with `Change: fix-it` and `Task: 1.1`, and 1.1 is open in `fix-it`'s `tasks.md`
- **WHEN** the start reader runs for `fix-it`
- **THEN** it refuses nothing, continues no branch, and its one note names the commit's short sha, `(partial)`, task 1.1, "finish that task" and "tick it with its records"

#### Scenario: two commits carrying an open gates task each get a note {#coding-loop/FR-10158/S2}
- **GIVEN** `main` holds two commits changing code with `Change: fix-it` and `Task: 1.1`, and 1.1 is open
- **WHEN** the start reader runs for `fix-it`
- **THEN** it refuses nothing and its two notes name both short shas

#### Scenario: the run starts and its prompt names the commit {#coding-loop/FR-10158/S3}
- **GIVEN** a product whose `origin/main` holds a commit `c 1.1: part of it (partial)` with `Change: c` and `Task: 1.1`, and 1.1 is open
- **WHEN** `mix lagrange.loop run c` runs with its preflight
- **THEN** the run starts and the first coder prompt names the commit's short sha and "finish that task"

### Requirement: `coding-loop/FR-10159` - a hand-back that cannot land is continued by the run

A hand-back branch of `coding-loop/FR-10011` SHALL refuse `mix lagrange.loop run CHANGE` only while it can land: while
git's text merge of its head into `origin/main`, no merge driver run, has no conflict. When every hand-back carrying
CHANGE conflicts with `origin/main`, the run SHALL start from the newest of them (by its head's committer time) unless
`--from` names CHANGE's branch, its prompt SHALL name that hand-back with its short head, and the base merge before its
first task SHALL bring `main` into it, so the conflict is resolved in the run (`coding-loop/FR-470`) or at its landing
(`coding-loop/FR-641`) and the hand-back's work is kept. A refusal names only the hand-backs that can land.

#### Scenario: a conflicting hand-back is continued, one that can land refuses {#coding-loop/FR-10159/S1}
- **GIVEN** `origin` holds `lane/fix-old` and the newer `lane/fix-new`, each with `Change: fix-it` and each changing `lib/a.ex`, which `main` changed after them
- **WHEN** the start reader runs for `fix-it`, then `lane/fix-clean` with `Change: fix-it` that merges cleanly is pushed and it runs again
- **THEN** the first run refuses nothing, continues from `origin/lane/fix-new` and notes `lane/fix-new` with its short head and "conflicts with main"; the second refuses naming `mix lagrange.ship lane/fix-clean` and not `lane/fix-new`, and continues nothing

#### Scenario: the run starts from the conflicting hand-back {#coding-loop/FR-10159/S2}
- **GIVEN** a product under `standing: [base_moved: :merge]` whose `origin` holds `lane/c-1` with `Change: c` changing `lib/app.ex`, which `main` changed after it
- **WHEN** `mix lagrange.loop run c` runs with its preflight and the merge turn resolves the conflict
- **THEN** the run converges, a coder prompt names "continues the hand-back lane/c-1", and the run's branch holds the head of `lane/c-1`

### Requirement: `coding-loop/FR-365` - the steward acts only by its policy

The host steward SHALL take an action only when the host's policy file names
the action, the repository and the trigger, and the action's own preconditions
hold: a land on a green prepush of the exact tree, a converge whose
`--check` diff touches only roles the policy lists, a staging deploy of a
green main. It SHALL treat a policy file it cannot parse as one that allows
nothing. Each action SHALL leave one decision-log row, written by the steward's
runner before and after the action, naming the trigger row, the policy entry,
the command and its result.

#### Scenario: an allowed land {#coding-loop/FR-365/S1}
- **GIVEN** a policy that allows landing Lagrange batches, and a batch whose prepush is green on its exact tree
- **WHEN** the steward reads the green row
- **THEN** it runs the land command once, and the decision log holds a start row and a result row naming the policy entry

#### Scenario: a converge outside the listed roles {#coding-loop/FR-365/S2}
- **GIVEN** a policy that allows converging the `loop_host` role, and a `--check` diff that also changes the `firewall` role
- **WHEN** the steward considers the converge
- **THEN** it does not converge and escalates the diff

#### Scenario: an unreadable policy {#coding-loop/FR-365/S3}
- **GIVEN** a policy file with a syntax error
- **WHEN** the steward starts
- **THEN** it takes no action, and the digest names the file and the error

### Requirement: `coding-loop/FR-366` - the steward is a separate identity that never approves its own work

The steward SHALL run as its own host account with its own key, hold no
production credential, and mark each commit and decision row it makes with
`Acted-By: steward`. It SHALL refuse to approve, land or deploy a change any
of whose commits carries `Acted-By: steward` or was written by a session the
steward started, and SHALL escalate it instead.

#### Scenario: a draft it wrote {#coding-loop/FR-366/S1}
- **GIVEN** a fix lane the steward started, now green and ready to land
- **WHEN** the steward considers landing it
- **THEN** it does not land it and the digest lists it for the orchestrator or person

#### Scenario: no production reach {#coding-loop/FR-366/S2}
- **GIVEN** the steward's account on the loop host
- **WHEN** its environment and key files are listed
- **THEN** none names a production host or key

### Requirement: `coding-loop/FR-367` - the steward has a budget and a kill switch

The steward SHALL stop acting for the rest of the UTC day when its turns or
tokens reach the policy's daily caps, and escalate once that it stopped. It
SHALL end an action that runs past the policy's timeout and record it as
failed. It SHALL stop and escalate when it is about to take an action that
it already took three times on the same trigger with no new row in between.
`mix lagrange.loop pause --steward` SHALL stop it before its next action,
and its runner SHALL check the pause before every action.

#### Scenario: the daily cap {#coding-loop/FR-367/S1}
- **GIVEN** a policy cap of 40 turns and a steward that has spent 40 today
- **WHEN** a new ask row lands
- **THEN** the steward takes no action, and the digest says it stopped at its cap until 00:00 UTC

#### Scenario: the kill switch {#coding-loop/FR-367/S2}
- **GIVEN** a steward with two queued actions
- **WHEN** a person runs `mix lagrange.loop pause --steward`
- **THEN** neither action starts, and `status` shows the steward paused with who paused it

#### Scenario: a thrash {#coding-loop/FR-367/S3}
- **GIVEN** a steward that reran the same failed step on the same commit three times with no new verdict row
- **WHEN** it would rerun it a fourth time
- **THEN** it stops acting on that trigger and escalates it

### Requirement: `coding-loop/FR-368` - what the policy cannot allow goes to one digest

The steward SHALL escalate, and never act on, a trigger that touches product
behaviour, money, stock, tenants, security, production, a loosened guard or
approval of its own work, whatever the policy says. It SHALL keep one open
digest item for the person, updating it in place with each escalation, its
trigger and the options it sees, and SHALL send the alert channel one notice
per digest update at most once an hour.

#### Scenario: a product change {#coding-loop/FR-368/S1}
- **GIVEN** a policy that by mistake allows approving every draft, and a draft that changes a product screen
- **WHEN** the steward considers approving it
- **THEN** it does not approve it and the digest lists it as product behaviour

#### Scenario: many escalations, one item {#coding-loop/FR-368/S2}
- **GIVEN** five escalations within an hour
- **WHEN** the person opens the inbox
- **THEN** there is one digest item listing five entries, and the alert channel sent one notice

### Requirement: `coding-loop/FR-369` - metrics shows asks, red idle time, untouched runs and wake cost

`mix lagrange.loop metrics` SHALL show, for each day, the asks raised, the
median and largest age of the asks open at the day's end, the minutes the
host held a red verdict with no queued or running work, and the share of
runs that closed with no answer, approval or command from a person or the
orchestrator. It SHALL also show the wake-ups of the orchestrator session
that day, and the tokens per wake (median and largest), summed from
`Lagrange.Loop.Spend` over the turns each wake started. A wake is a turn of a
session the policy names as the orchestrator that begins with a host event
(an alert, an inbox item, a waiter's exit) and not with a person's message.
With `--weeks N` it SHALL show both figures per ISO week with the change from
the week before, and SHALL open one inbox item when wakes per day or tokens
per wake in a week is not below the week before, until the policy's floor for
that figure is reached.

#### Scenario: a day's new figures {#coding-loop/FR-369/S1}
- **GIVEN** on one day 12 asks, three of them open at the end aged 2, 5 and 9 hours, a red verdict idle from 03:00 to 03:40, and 10 runs of which 7 closed with only steward and rule actions
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 12 asks, median age 5 h, largest 9 h, 40 red idle minutes and an untouched share of 0.7

#### Scenario: wakes and their cost {#coding-loop/FR-369/S2}
- **GIVEN** an orchestrator session with 4 turns on one day: 3 started by host events costing 20000, 50000 and 90000 tokens in Spend, and 1 started by a person's message
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 3 wakes, median 50000 tokens per wake and largest 90000, and the person's turn is not counted

#### Scenario: a week that does not fall {#coding-loop/FR-369/S3}
- **GIVEN** week W46 with 6 wakes a day at 40000 tokens per wake, week W47 with 6 wakes a day at 45000, and a policy floor of 2 wakes a day
- **WHEN** `metrics --weeks 2` runs
- **THEN** it shows W47 with wakes 0 percent and tokens +12.5 percent against W46, and one inbox item is open naming tokens per wake

### Requirement: `coding-loop/FR-439` - one verdict waiter per batch chain wakes the orchestrator only when it must

The host SHALL keep one verdict waiter per chain of batches (the batches a
landing order sends one after another on one repository), created with the
chain's first batch, joined by each later batch, and ended when the chain
ends. The waiter is a runner process and SHALL start no model turn while it
waits. It SHALL wake the orchestrator or the person only on a red verdict
that no rule of `act-on-every-red-verdict-at-once` handles, on an ask outside
the policy (`coding-loop/FR-365`), or once when every batch of the chain is
green. A red a rule handles, an ask the policy answers and a green batch
that is not the last of its chain SHALL wake no one.

#### Scenario: a chain of three batches {#coding-loop/FR-439/S1}
- **GIVEN** a chain of three batches, where the second goes red once on a failure a rule reruns, and then all three are green
- **WHEN** the chain runs
- **THEN** one waiter existed, and the orchestrator was woken exactly once, when the third batch went green

#### Scenario: a red nobody handles {#coding-loop/FR-439/S2}
- **GIVEN** a chain whose first batch fails a step that no rule handles
- **WHEN** the verdict row arrives
- **THEN** the orchestrator is woken at once, naming the batch and the failed step, and the chain's waiter stays open for the other batches

#### Scenario: an ask the policy answers {#coding-loop/FR-439/S3}
- **GIVEN** an overflow ask of a shape the policy lists, raised during a chain
- **WHEN** the steward answers it
- **THEN** no wake occurs and the answer is a decision-log row

#### Scenario: no second waiter {#coding-loop/FR-439/S4}
- **GIVEN** a chain with a waiter and a second batch added to it
- **WHEN** the waiters are listed
- **THEN** there is one waiter for the chain

### Requirement: `coding-loop/FR-10457` - a turn as a pool account owns Phoenix's template target

Before the agent CLI starts as a pool account, the as-user script SHALL replace `deps/phoenix/priv/templates/phx.gen.live/core_components.ex.eex` of the worktree, when another account owns it, with this account's copy, contents, mode and times kept, through the group-writable directory, and SHALL name on standard error a file it could not replace. A file this account owns, or no file, SHALL stay as it is.

#### Scenario: another account's template target becomes the turn's own {#coding-loop/FR-10457/S1}
- **GIVEN** a worktree whose Phoenix template target another account owns
- **WHEN** a turn as a pool account starts there
- **THEN** the target is a new file of the turn's account with the same contents, no temporary file is left beside it, and a target the account already owns keeps its inode

### Requirement: `coding-loop/FR-10458` - a focused run with no container engine goes to a seat

When `mix lagrange.focus` would run its files on this host, `lagrange-lane-run` is on `PATH` and `docker info` does not succeed within 10 seconds, it SHALL run `lagrange-lane-run REPO files:PATH,... --wait 1800` in the checkout, REPO the base name of the `origin` remote without `.git`, print one line `route: no docker here; ` followed by that command, stream its output and end with its exit status. Otherwise it SHALL run `mix test` here as before. Through the alias `Lagrange.Loop.MixAlias` gives a project, `mix lagrange.focus` SHALL load the build in place with no dependency check and no compile, and compile the dependencies first only when the task is not built, so a turn as a pool account in a slot another account built reaches the route.

#### Scenario: no docker sends the files to lagrange-lane-run {#coding-loop/FR-10458/S1}
- **GIVEN** a checkout with origin `/srv/git/lagrange.git`, a `docker` that fails and a `lagrange-lane-run` on `PATH`
- **WHEN** `mix lagrange.focus` runs two test files on a local route
- **THEN** `lagrange-lane-run lagrange files:A,B --wait 1800` runs in the checkout, the line naming it is printed and the run ends with its exit status

#### Scenario: a focused run on a built checkout compiles nothing {#coding-loop/FR-10458/S2}
- **GIVEN** a project whose build holds the `lagrange.focus` task, and a dependency source changed since
- **WHEN** `mix lagrange.focus PATH` runs
- **THEN** the task runs, no file of the build changes and no `Compiling` line is written

### Requirement: `coding-loop/FR-10459` - a switched slot invokes the platform's skills by name

`Slot.switch/4` SHALL link each skill directory of the first of `packages/gatehouse_openspec`, `deps/gatehouse_openspec` and `deps/lagrange/packages/gatehouse_openspec` holding `priv/claude_plugin/skills/` into the slot's `.claude/skills/<name>` where the slot has no entry of that name, and SHALL list each link as `/.claude/skills/<name>` in the repository's `info/exclude`, so the slot stays clean and no commit takes it.

#### Scenario: the platform's skill resolves by name and the slot is clean {#coding-loop/FR-10459/S1}
- **GIVEN** a repository tracking the platform's `lagrange-lane-protocol` skill and a product skill under `.claude/skills/own`
- **WHEN** a slot is switched to it, and switched again
- **THEN** `lagrange-lane-protocol` and `own` both resolve by bare name each time and `git status --porcelain` is empty

### Requirement: `coding-loop/FR-480` - the coder proves its diff with the affected tests and leaves the gate to the runner

In a coder turn whose fixed text says the runner commits each task, the
coder's fixed text and the coder's system prompt SHALL say to run
`mix format`, then `mix gatehouse.affected --since HEAD` in the foreground,
fix what fails and end the turn, and SHALL say that the runner's check after
the turn is the task's proof and that its findings come back as the next
prompt. Neither SHALL tell the coder to run `mix precommit`, `mix prepush` or
`mix gatehouse.run`. Under `loop: [turn_waits: :deny]` (the default) the
loop's settings layer SHALL refuse a Bash call in the turn whose command runs
`mix precommit`, `mix prepush` or `mix gatehouse.run`, with a reason that names
`mix gatehouse.affected --since HEAD` and says the runner runs the gate after
the turn. `mix gatehouse.step NAME` SHALL pass. `lagrange-lane-protocol` SHALL
give the same rule for a prompt that says the runner commits each task, and
SHALL keep `mix precommit` after each task for a lane.

#### Scenario: the coder's prompt names the affected tests {#coding-loop/FR-480/S1}
- **WHEN** the loop builds a coder's first prompt and its system prompt
- **THEN** the fixed text names `mix gatehouse.affected --since HEAD` and says the runner's check is the proof, and neither text names `mix precommit`

#### Scenario: the gate in a coder turn is refused {#coding-loop/FR-480/S2}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `cd /wt && MIX_ENV=test mix precommit`
- **THEN** the call is refused, and the reason names `mix gatehouse.affected --since HEAD` and the runner's gate

#### Scenario: a single step passes {#coding-loop/FR-480/S3}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `mix gatehouse.step credo` or `mix gatehouse.affected --since HEAD`
- **THEN** the call runs

### Requirement: `coding-loop/FR-481` - the coder's turn holds no waiting shell and no background job

Under `loop: [turn_waits: :deny]` (the default) the loop's settings layer
SHALL hold a `PreToolUse` rule on Bash that refuses a call whose command holds
`sleep` as a command word, an `until` loop, a `while true` or `while :` loop,
`tail -f`, `tail -F` or `--follow`, or whose input sets `run_in_background`,
each with a reason that says to run the command in the foreground with an
explicit `timeout` and names `mix gatehouse.heavy wait ID` for a run of the
heavy-run queue. Every refusal of this requirement and of `coding-loop/FR-480`
SHALL be one line of the form `turn-waits: RULE refused. Instead: ALTERNATIVE`,
where ALTERNATIVE names the allowed command, and the runner's gate where the
refused call ran or waited on a gate. The rules SHALL be read from one rules
file that the loop's adherence count (`coding-loop/FR-484`) reads too. A command word SHALL be one at the start of the command or
after `;`, `&&`, `||`, `|`, `(`, `do`, `then` or `else`; the same words inside
an argument or a quoted string SHALL pass, and so SHALL a `while read` loop.
The coder's tools SHALL NOT include Monitor and SHALL include TaskStop. Under
`turn_waits: :allow` the settings layer SHALL hold neither this rule nor the
refusal of `coding-loop/FR-480`, and the coder's tools SHALL include Monitor.

#### Scenario: a poll on a file is refused {#coding-loop/FR-481/S1}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `until [ -s /tmp/out.exit ]; do sleep 5; done`
- **THEN** the call is refused with one line that starts `turn-waits: until refused. Instead:`, says to run the command in the foreground with an explicit `timeout` and names `mix gatehouse.heavy wait ID`

#### Scenario: a counted poll is refused {#coding-loop/FR-481/S2}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `for i in $(seq 1 30); do grep -q "^exit " log && break; sleep 10; done`
- **THEN** the call is refused

#### Scenario: a background job is refused {#coding-loop/FR-481/S3}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `mix test` with `run_in_background` set
- **THEN** the call is refused with one line that starts `turn-waits: background refused. Instead:` and names the foreground run and the runner's gate

#### Scenario: the words inside arguments pass {#coding-loop/FR-481/S4}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash calls run `grep -n sleep lib/a.ex`, `echo "until done"` and `git -C /wt log | while read l; do echo "$l"; done`
- **THEN** each call runs

#### Scenario: the setting turns the rules off {#coding-loop/FR-481/S5}
- **GIVEN** `loop: [turn_waits: :allow]`
- **WHEN** the loop builds the coder's settings layer and tools
- **THEN** the layer holds no `PreToolUse` entry and the tools include Monitor

### Requirement: `coding-loop/FR-482` - each turn records its tool wait and its batching, and `metrics` prints them

Each `turn` event and its `loop_turn` envelope SHALL hold `tool_wait_ms`, the
turn's `result` event `duration_ms` less its `duration_api_ms` floored at 0, or
`nil` when either is missing, and `tool_messages`, the number of model calls of
the turn that hold at least one tool call. `mix lagrange.loop metrics`
(`coding-loop/FR-275`) SHALL show for each day and for the total row: `wait`,
the sum of `tool_wait_ms` over the sum of `wall_ms` of the turns that hold
both, as a percent, with target under 40; `tools/msg`, the sum of
`tool_calls` over the sum of `tool_messages`, with target at least 1.4; and
`cache/task`, the mean `cache_read` of the day's `closed` events. A figure
that misses its target SHALL be marked `!`. `--json` SHALL give each figure as
a number, or `null` for a day with no event that holds it.

#### Scenario: a turn's figures {#coding-loop/FR-482/S1}
- **GIVEN** a recorded turn stream with 3 model calls, 2 of them holding tool calls (one call, then two), and a `result` event with `duration_ms` 9000 and `duration_api_ms` 2500
- **WHEN** the runner records the turn
- **THEN** the `turn` event and the `loop_turn` envelope hold `tool_wait_ms` 6500, `tool_messages` 2 and `tool_calls` 3

#### Scenario: a stream with no durations {#coding-loop/FR-482/S2}
- **GIVEN** a turn stream whose `result` event holds no `duration_api_ms`
- **WHEN** the runner records the turn
- **THEN** `tool_wait_ms` is `nil`, not 0

#### Scenario: a day's wait and batching against the targets {#coding-loop/FR-482/S3}
- **GIVEN** on one day two `turn` events with `wall_ms` 10000 and 30000, `tool_wait_ms` 6000 and 18000, `tool_calls` 4 and 6, `tool_messages` 4 and 4, and two `closed` events with `cache_read` 100000 and 300000
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows `wait` 60.0 marked `!`, `tools/msg` 1.25 marked `!` and `cache/task` 200000

### Requirement: `coding-loop/FR-483` - the coder's system prompt teaches its tool rules by example

The coder's system prompt SHALL hold three tagged blocks, `<use_parallel_tool_calls>`,
`<finish_the_turn>` and `<long_jobs>`, and SHALL NOT hold the sentence that
tells the coder to wait for a backgrounded job's completion notice. Each block
SHALL state what to do with its reason in one clause, and SHALL hold one line
that starts `Good:` and one that starts `Bad:`; each block SHALL be 3 to 6
lines between its tags. `<use_parallel_tool_calls>` SHALL say that calls that
do not depend on each other are made in one message, and its example SHALL set
one message with three independent read calls against three messages with one
call each. `<finish_the_turn>` SHALL set `mix gatehouse.affected --since HEAD`
followed by the end of the turn against `mix precommit` followed by a sleep.
`<long_jobs>` SHALL set a foreground command with an explicit `timeout`
against `run_in_background` followed by an `until` and `sleep` poll, and SHALL
name the runner's gate and `mix gatehouse.heavy wait ID`. The rendered system
prompt SHALL equal a golden file kept with the tests. The loop branch of
`lagrange-lane-protocol` SHALL state the same three rules with the same
examples.

#### Scenario: the rendered prompt matches its golden file {#coding-loop/FR-483/S1}
- **WHEN** the loop renders the coder's system prompt
- **THEN** it equals `test/fixtures/loop/prompts/coder_system.txt` byte for byte

#### Scenario: each block holds its example pair {#coding-loop/FR-483/S2}
- **WHEN** the rendered system prompt is split into its tagged blocks
- **THEN** there are exactly the three blocks, each 3 to 6 lines with one `Good:` and one `Bad:` line, and no text says to wait for a completion notice

### Requirement: `coding-loop/FR-484` - the loop counts adherence and tells the orchestrator when it lasts below target

Each `turn` event and its `loop_turn` envelope SHALL hold `refused_waits`, the
tool results of the turn whose text starts with `turn-waits:`, and `polls`,
the Bash calls whose command matches a wait rule of the rules file of
`coding-loop/FR-481` (`sleep`, `until`, `while-true`, `follow`) and whose
result is not a refusal. `mix lagrange.loop metrics --by-change` SHALL print
one row per change over the window with its turns, `tools/msg`, `wait`,
`refused_waits` and `polls`, a target miss marked `!`; `polls` SHALL have
target 0. Once per UTC day the loop SHALL read the last 7 UTC days of `turn`
events; when each of them holds turns and its `tools/msg` is under 1.4, the
loop SHALL open one inbox item with `addressee: "orchestrator"` and key
`prompt-adherence:tools-per-message`, whose reason gives the 7 daily figures
and asks for a revision of the coder's prompt. It SHALL NOT address the person,
and SHALL NOT open a second item while one with that key is open.

#### Scenario: a turn's adherence counts {#coding-loop/FR-484/S1}
- **GIVEN** a recorded turn stream with a Bash call refused with `turn-waits: sleep refused. Instead: ...`, a Bash call `until [ -s f ]; do sleep 1; done` that ran, and a Bash call `grep -n sleep lib/a.ex`
- **WHEN** the runner records the turn
- **THEN** the `turn` event holds `refused_waits` 1 and `polls` 1

#### Scenario: a row per change {#coding-loop/FR-484/S2}
- **GIVEN** in the window turns of change `a` with `tool_calls` 6 over `tool_messages` 4 and no polls, and of change `b` with 4 over 4 and 2 polls
- **WHEN** `metrics --by-change --json` runs
- **THEN** `a` shows `tools/msg` 1.5 with no mark, and `b` shows `tools/msg` 1.0 and `polls` 2, both marked `!`

#### Scenario: a week under target asks the orchestrator once {#coding-loop/FR-484/S3}
- **GIVEN** turns on each of the last 7 UTC days with `tools/msg` 1.1 each day
- **WHEN** the daily pass runs twice
- **THEN** one open inbox item with key `prompt-adherence:tools-per-message` and addressee `orchestrator` lists the 7 figures, and no item addresses the person

#### Scenario: one good day keeps the item closed {#coding-loop/FR-484/S4}
- **GIVEN** the days of S3 with the fourth day at 1.6
- **WHEN** the daily pass runs
- **THEN** no item with that key opens

### Requirement: `coding-loop/FR-777` - the coder's prompt names the kinds of blocker and what is never one

The coder's system prompt SHALL NOT hold the sentence "set `blocked` to
that blocker". In its opening paragraph it SHALL tell the coder, when the
task cannot be done in the checkout, to change nothing and set `blocked`
to an object with its `kind`, the task or change it waits `on`, and its
`evidence`, the command and its output line or the file and line read; it
SHALL name the four kinds `waits_on_task`, `waits_on_change`,
`needs_person` and `missing_machine`; it SHALL say that the runner waits
by itself on the first two and asks a person only for the last two; and it
SHALL say that a gate queued behind another run, a test result the coder
has not seen, and an edit to a test file the change's tasks or contract
declare are never blockers, naming `mix gatehouse.heavy wait ID` and the
runner's gate for the first. The prompt SHALL keep the three tagged blocks
of `coding-loop/FR-483` unchanged and SHALL NOT name `mix precommit`, `mix
prepush` or `mix gatehouse.run` outside a `Bad:` line. The loop branch of
`lagrange-lane-protocol` SHALL state the same rules.

#### Scenario: the pinned blocker text {#coding-loop/FR-777/S1}
- **WHEN** the loop renders the coder's system prompt
- **THEN** it holds "set `blocked` to an object with its `kind`", each of the four kind names, "The runner waits by itself on `waits_on_task` and `waits_on_change` and asks a person only for `needs_person` and `missing_machine`", "These are never blockers: a gate queued behind another run" and "an edit to a test file that this change's tasks or contract declare", and does not hold "set `blocked` to that blocker"

#### Scenario: the earlier guards still hold {#coding-loop/FR-777/S2}
- **WHEN** the rendered system prompt is split into its tagged blocks and its lines outside `Bad:` lines are read
- **THEN** there are exactly the three blocks of `coding-loop/FR-483`, "the runner's check after the turn is the task's proof" is present, and `mix precommit`, `mix prepush` and `mix gatehouse.run` are absent

### Requirement: `coding-loop/FR-778` - the closing note's `blocked` is a structured field

The closing note's schema SHALL give `blocked` as an object with `kind`,
one of `waits_on_task`, `waits_on_change`, `needs_person` and
`missing_machine`; `on`, the task id or change name waited on; `evidence`;
and `text`; `kind` and `evidence` required. The runner SHALL accept a
string `blocked` as kind `unclassified` with that text and SHALL park it
as it parks a blocked note today.

#### Scenario: the schema's shape {#coding-loop/FR-778/S1}
- **WHEN** the closing note's schema is read
- **THEN** `blocked` is an object whose `kind` enumerates exactly the four kinds and whose required keys are `kind` and `evidence`

#### Scenario: a string from an older session {#coding-loop/FR-778/S2}
- **GIVEN** a recorded turn whose closing note sets `blocked` to the string "waits for change x to land"
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 1.1: waits for change x to land` and the `verdict` event's `blocked_kind` is `unclassified`

### Requirement: `coding-loop/FR-779` - the runner waits on a wait and asks only for a person or a machine

A blocked note of kind `waits_on_task` SHALL place the hold `after:ON` of
`coding-loop/FR-766`; one of kind `waits_on_change` SHALL place the hold
`change:ON`, which SHALL lift when the named change's archive commit or
its landed branch is on the base. Neither SHALL open an ask or an inbox
item. A note of kind `needs_person` or `missing_machine` SHALL park the
run with the ask `blocked: task ID: KIND: TEXT (evidence: EVIDENCE)`. The
`verdict` event of every blocked note SHALL carry `blocked_kind`, and each
day row of `metrics --days N --json` SHALL carry `blocked`, the count of
blocked notes per kind.

#### Scenario: a wait on an earlier task is a hold {#coding-loop/FR-779/S1}
- **GIVEN** task 2.1 whose note sets `blocked` to kind `waits_on_task`, on `1.1`, evidence "git -C W log --oneline: no commit of task 1.1"
- **WHEN** the runner judges the turn
- **THEN** no ask and no inbox item open, and `status` lists `after:1.1` for 2.1

#### Scenario: a wait on another change lifts by itself {#coding-loop/FR-779/S2}
- **GIVEN** a note of kind `waits_on_change` on change `x`, with evidence
- **WHEN** the runner judges the turn, and later the archive commit of `x` reaches the base
- **THEN** `status` lists `change:x` with no ask, and once the commit is on the base the task runs with no answer

#### Scenario: a person item carries its kind and evidence {#coding-loop/FR-779/S3}
- **GIVEN** a note of kind `needs_person`, text "sign in to the provider console", evidence "provider login: 401"
- **WHEN** the runner judges the turn
- **THEN** the run parks with the ask `blocked: task 2.1: needs_person: sign in to the provider console (evidence: provider login: 401)`

#### Scenario: blocked notes are counted by kind {#coding-loop/FR-779/S4}
- **GIVEN** on one day two `waits_on_task` notes, one `needs_person` note and one string note
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day's `blocked` reads `waits_on_task` 2, `needs_person` 1, `unclassified` 1

### Requirement: `coding-loop/FR-780` - a blocked note that is not a blocker goes back to the coder once

Before routing a blocked note the runner SHALL check it, first match
wins: with no `evidence` it SHALL resume the session with the line "a
blocked note names its evidence"; with `evidence` that names a queued gate
it SHALL neither resume nor park, and SHALL judge the turn as finished and
run its gate on the tree; with kind `needs_person` and `evidence` naming
`test_integrity` and a test file the change's tasks or contract name, it
SHALL resume the session with a line naming `verification/FR-1389`; with
kind `waits_on_task` whose task's commit is on the branch, it SHALL resume
the session naming that commit. A run SHALL be resumed at most once this
way; the same note again SHALL park as an ask that quotes the rule.

#### Scenario: no evidence, one resume {#coding-loop/FR-780/S1}
- **GIVEN** a note of kind `missing_machine` with empty `evidence`, then the same note from the resumed session
- **WHEN** the runner judges each turn
- **THEN** the first resumes the session with "a blocked note names its evidence", and the second parks with an ask that quotes that rule

#### Scenario: a queued gate is not a blocker {#coding-loop/FR-780/S2}
- **GIVEN** a note of kind `needs_person`, evidence "Gate not run: queued behind a heavy run"
- **WHEN** the runner judges the turn
- **THEN** no ask opens, no resume is sent, and the runner's gate runs on the turn's tree

#### Scenario: a declared test edit is not a person item {#coding-loop/FR-780/S3}
- **GIVEN** a change whose task 1.2 names `test/a_test.exs`, and a note of kind `needs_person`, evidence "test_integrity: test/a_test.exs changed, no implementation file"
- **WHEN** the runner judges the turn
- **THEN** no ask opens and the session is resumed with a line naming `verification/FR-1389`

#### Scenario: the awaited task is already here {#coding-loop/FR-780/S4}
- **GIVEN** a note of kind `waits_on_task` on `1.1`, and the run's branch holding task 1.1's commit `abc1234`
- **WHEN** the runner judges the turn
- **THEN** no hold is placed and the session is resumed with "task 1.1 is on this branch at abc1234"

### Requirement: `coding-loop/FR-464` - a dependency archived without its index row is satisfied

The watch SHALL count a dependency as archived when its name is a row of `INDEX.tsv` or when the archive holds a directory for it (the directory name less its `YYYY-MM-DD-` prefix). A change whose every dependency is archived by either test SHALL start as the start rule of `coding-loop/FR-016` says, and SHALL NOT be reported as naming no change.

#### Scenario: a directory without a row {#coding-loop/FR-464/S1}
- **GIVEN** change `B` approved and planned, depending on `A`, an archive directory `2026-11-14-A` and an `INDEX.tsv` with no row for `A`
- **WHEN** the watch ticks
- **THEN** a loop starts for `B` and no row of the tick names `A` as naming no change

#### Scenario: no directory and no row {#coding-loop/FR-464/S2}
- **GIVEN** the same `B` and no directory or row for `A`
- **WHEN** the watch ticks
- **THEN** `B` does not start and the tick names `A` as naming no change

### Requirement: `coding-loop/FR-2358` - the watch builds its checkout with its own mix

The watch's build of its checkout (`coding-loop/FR-1962`) and the compile of its code follow (`coding-loop/FR-966`)
SHALL run the `mix` of the `bin` directory of the Elixir that runs the watch (`coding-loop/FR-2228`), never a `mix`
found on `PATH`, where a loop host's `lagrange-mix` comes first. With no `mix` and `elixir` in that directory, the
build SHALL fail naming it, as a build that did not finish.

#### Scenario: the wrapper on PATH does not build the watch's checkout {#coding-loop/FR-2358/S1}
- **GIVEN** a toolchain whose `bin` holds `mix` and `elixir`, and a `PATH` whose first `mix` is a wrapper
- **WHEN** the watch builds its checkout at boot, and when it follows a landing of loop code
- **THEN** each compile runs the toolchain's `mix compile` in the checkout, and the wrapper runs nothing

### Requirement: `coding-loop/FR-357` - a landing forecasts conflicts and packs batches

Before it merges anything, the landing SHALL test each lane against the
mirror's main and each pair of lanes with a merge that writes no ref, and
SHALL put two lanes in different batches when they conflict, or change a
common path that has no merge driver. A lane that conflicts with the
mirror's main SHALL leave every batch and return to its lane with the
paths. `--plan` SHALL print the batches, each lane's changed paths and each
conflict, and change nothing.

#### Scenario: two lanes on one prose file {#coding-loop/FR-357/S1}
- **GIVEN** lanes A and B that both edit `docs/agents/gates.md`, and lane C that edits other paths
- **WHEN** `mix lagrange.land A B C --plan` runs
- **THEN** it prints two batches, A with C and B alone, names `docs/agents/gates.md`, and no ref moved

#### Scenario: overlap only on driver paths {#coding-loop/FR-357/S2}
- **GIVEN** lanes A and B whose only common path is `docs/agents/measurements.md`, declared `merge=union`
- **WHEN** the plan is made
- **THEN** A and B share one batch

#### Scenario: a lane that conflicts with main {#coding-loop/FR-357/S3}
- **GIVEN** lane D that conflicts with the mirror's main in `config.ex`
- **WHEN** the plan is made
- **THEN** D is in no batch and the output names D, `config.ex` and the command that merges main into D

### Requirement: `coding-loop/FR-358` - hot bookkeeping files merge by driver

The repository SHALL declare a merge driver for each append-only ledger, for
`tasks.md`, and for each generated file with a writer, and `mix setup` SHALL
register them. The `tasks` driver SHALL resolve a conflict on a line that
differs between the sides only in its checkbox by keeping the ticked side,
and SHALL leave every other conflict. The `regenerate` driver SHALL run the
file's writer on the merged tree and fail when the writer fails.

#### Scenario: a tick on both sides {#coding-loop/FR-358/S1}
- **GIVEN** two branches, one ticking task 1.1 and one ticking task 1.2 of the same `tasks.md`, with the other's line unchanged
- **WHEN** they merge
- **THEN** both tasks are ticked and no conflict remains

#### Scenario: a reworded task conflicts {#coding-loop/FR-358/S2}
- **GIVEN** two branches that reword the text of task 1.1 differently
- **WHEN** they merge
- **THEN** the conflict on task 1.1 remains

#### Scenario: a generated snapshot {#coding-loop/FR-358/S3}
- **GIVEN** two branches that each add a public function and so change `api.snapshot`
- **WHEN** they merge
- **THEN** `api.snapshot` equals what its writer produces on the merged tree

### Requirement: `coding-loop/FR-359` - one command lands a batch to the push

`mix lagrange.land BRANCH... --batch NAME` SHALL, in this order: plan the
batches, merge each batch in a throwaway detached worktree on the mirror's
main, rehearse every pending change of the batch in one turn, queue the
batch's prepush through the heavy-run queue and wait on it by id, and on a
green verdict import the pass for the batch head. With `--push` it SHALL
then move `main` and `green` to the head only if both still hold the values
it read, and otherwise merge the moved main and run again once. A red batch
of more than one lane SHALL be bisected as `testing/FR-1221` says. The
command SHALL make no commit on, and leave no change in, the caller's
checkout.

#### Scenario: a green batch lands {#coding-loop/FR-359/S1}
- **GIVEN** lanes A and C that the plan puts in one batch, a pending rehearsal in A, and a green queued prepush
- **WHEN** `mix lagrange.land A C --batch b1 --push` runs
- **THEN** the rehearsal ran in one turn, the pass is recorded for the batch head, `main` and `green` hold it, and the caller's checkout is unchanged

#### Scenario: main moved during the prepush {#coding-loop/FR-359/S2}
- **GIVEN** a green batch whose push finds `main` moved by another landing
- **WHEN** the compare-and-swap fails
- **THEN** the command merges the new main, runs the prepush once more and pushes only on green, and a second move stops it naming both heads

#### Scenario: a red batch bisects {#coding-loop/FR-359/S3}
- **GIVEN** a batch of four lanes whose third fails the prepush
- **WHEN** the command runs with `--push`
- **THEN** the other three land and the third is named with its failed steps, as `testing/FR-1221` says

#### Scenario: no push without the flag {#coding-loop/FR-359/S4}
- **GIVEN** a green batch
- **WHEN** the command runs without `--push`
- **THEN** it prints the one push command and no remote ref moved

### Requirement: `coding-loop/FR-440` - a landing checks the product's derived files before it takes a prepush seat

`mix lagrange.land` SHALL, after the merge and before it enqueues the prepush, run each check the product declares in `derived:` of its `.gatehouse.exs` (a name, a check command, a fix command, a kind of `:regenerable` or `:reviewed`, and a cap in seconds), in the merged worktree. A check that fails SHALL stop the landing before any seat is taken, naming the check and its fix command. For a `:regenerable` check the command SHALL first run the fix, commit its output in a commit of its own on the batch branch, and run the check again; it stops only if the check still fails. For a `:reviewed` check, such as pending code generation that writes a migration, the command SHALL never run the fix or commit anything, and SHALL report the fix command and the lane that needs it. A check that does not finish within its cap SHALL be reported `unchecked` and SHALL NOT stop the landing. A product that declares no `derived:` runs nothing.

#### Scenario: a stale derived section is regenerated {#coding-loop/FR-440/S1}
- **GIVEN** a batch whose merged tree has a stale `:regenerable` derived section, and a green prepush
- **WHEN** `mix lagrange.land` runs
- **THEN** the batch branch gains one commit holding only the regenerated file, the check passes on the second run, and the prepush is enqueued after that commit

#### Scenario: pending code generation stops the landing in seconds {#coding-loop/FR-440/S2}
- **GIVEN** a `:reviewed` check that fails because a resource gained timestamps and no migration exists
- **WHEN** `mix lagrange.land` runs
- **THEN** it exits non-zero within the check's cap naming the check, its fix command and the lane, it commits nothing, and no prepush is enqueued

#### Scenario: a check past its cap does not block {#coding-loop/FR-440/S3}
- **GIVEN** a declared check that runs longer than its cap
- **WHEN** `mix lagrange.land` runs
- **THEN** the report lists the check as `unchecked` and the prepush is enqueued

#### Scenario: no declaration, no checks {#coding-loop/FR-440/S4}
- **GIVEN** a product whose `.gatehouse.exs` has no `derived:`
- **WHEN** `mix lagrange.land` runs
- **THEN** no derived check starts and the landing proceeds as before

### Requirement: `coding-loop/FR-10320` - a task-gate scope ends with the run unit that started it

A user scope unit `Lagrange.Loop.Gate` starts for a local gate run SHALL be bound to the user unit the starting process runs in (`BindsTo=` and `After=` that unit), so stopping that unit, or its main process dying by any signal, stops the scope and every process in it. A task-gate attempt SHALL start its scope under a name no earlier attempt used, a retry included. A process outside a user unit SHALL start the scope unbound.

#### Scenario: a stopped run unit leaves no task-gate scope {#coding-loop/FR-10320/S1}
- **GIVEN** a run unit whose task gate runs in its scope with a forked grandchild
- **WHEN** the run unit is stopped
- **THEN** within 10 s no `lagrange-task-gate-` scope of it and no process of the gate remains

#### Scenario: a SIGKILLed run BEAM leaves no task-gate scope {#coding-loop/FR-10320/S2}
- **GIVEN** the same run unit
- **WHEN** its BEAM is killed with `SIGKILL`
- **THEN** within 10 s no `lagrange-task-gate-` scope of it and no process of the gate remains

### Requirement: `coding-loop/FR-10321` - a warm or slot lock is held by the kernel for its taker

`Lagrange.Loop.Warm.take_lock/1`, the lock of a warm key, of the seed scratch and of a pool's takes (`coding-loop/FR-446`, `coding-loop/FR-835`), SHALL be a `flock(1)` held for a port the taking Erlang process owns, released by `release_lock/1` or by the end of that process or of its OS process. At most one taker SHALL hold a lock at any instant. A lock file whose holder ended SHALL be taken whatever pid it names, and a pid it names SHALL NOT hold it. Prune SHALL spare a key whose lock the kernel holds.

#### Scenario: sixteen processes with killed holders never hold a lock at once {#coding-loop/FR-10321/S1}
- **GIVEN** a key's lock file naming a dead pid and 16 OS processes building the key 12 times each
- **WHEN** a holder is SIGKILLed while it holds the lock, 6 times
- **THEN** no process enters the build while another that was not killed is inside it

#### Scenario: a killed Erlang holder frees the lock {#coding-loop/FR-10321/S2}
- **GIVEN** a lock an Erlang process of this BEAM took
- **WHEN** that process is killed with `:kill`
- **THEN** another process takes the lock, and a lock file naming this BEAM's live pid with no holder is taken at once

### Requirement: `coding-loop/FR-10322` - a slot switch kills what the slot's last run unit left

`Lagrange.Loop.Slot.switch/4` run by a run unit SHALL record that unit's cgroup and its inode beside the slot (`<n>.cgroup`). Before it resets the slot, a switch SHALL kill every process of the recorded cgroup, of any account and wherever its working directory, when the cgroup is still the one recorded and is neither the switching process's own nor an ancestor of it, then stop the processes whose working directory lies in the slot (`coding-loop/FR-2043`).

#### Scenario: a process the last run left outside the slot is killed {#coding-loop/FR-10322/S1}
- **GIVEN** a run unit that switched the slot and left a process whose working directory is `/`
- **WHEN** another process switches the slot
- **THEN** within 5 s that process is gone and the switch returns `:ok`

### Requirement: `coding-loop/FR-10323` - no claim reads or writes FETCH_HEAD

`Lagrange.Loop.Claims` SHALL read `main` and a claim's object through a ref of the call's own, removed after, and SHALL neither read nor write `FETCH_HEAD`.

#### Scenario: FETCH_HEAD is left alone {#coding-loop/FR-10323/S2}
- **GIVEN** a root whose `FETCH_HEAD` holds another fetch's line and a claim whose head is not its base
- **WHEN** the claims are read, a held change is claimed and a free one is claimed
- **THEN** `FETCH_HEAD` is unchanged and no fetched ref remains

### Requirement: `coding-loop/FR-10397` - every arrived task-gate verdict is absorbed

Each time the runner drains the task-gate verdicts that arrived, it SHALL absorb every item of the drain, in order, exactly once: record its `task_verdict`, stash its red for the next turn of its change, rerun its harness end or record its supersession. A gaming verdict SHALL refuse the next turn of its own change, whichever change the runner is on, and SHALL NOT stop the absorption of the items after it.

#### Scenario: a red after a gaming item in one drain is kept {#coding-loop/FR-10397/S1}
- **GIVEN** the task gate of task 1.1 ends gaming and that of task 1.2 ends red, and both arrive before the same turn
- **WHEN** the runner drains them
- **THEN** a `task_verdict` is recorded for 1.1 and for 1.2, and the run is refused for gaming

### Requirement: `coding-loop/FR-10398` - one classifier gives a log its owner

`Lagrange.Loop.Verdict.classify/1` SHALL give a failed gate or train run one owner, `code`, `harness` or `base_red`, and a cause, from its exit status, log, environment, failing steps, findings, failures and memory-pressure reading, by ordered rules where the first match wins. The gate's parse, the run class, the harness verdict and the train class SHALL take the owner from it. A dependency that could not compile, a stop at the wall time or exit 124, an exit 137 or a VM-ceiling halt, a run whose log holds the memory end of `deployment/FR-12307`, whatever it printed before, and a train red of timeouts over enough shards and files whose memory pressure was not read SHALL be `harness`; a failed run naming no step, finding or failure SHALL be `harness`. No other module of the verdict path SHALL define a `classify` or a `harness?`. A VM-ceiling halt is the harness's because the ceiling is the seat's share (`verification/FR-1179`); `coding-loop/FR-1590` keeping it `real` is retired by SCR-001 of this change.

#### Scenario: stored incident logs have one owner {#coding-loop/FR-10398/S1}
- **GIVEN** the stored logs of the 12-04 hostname red, the 12-05 serial exit 137, the 12-13 dependency compile failure, the 12-19 VM-ceiling halt and a 12-19 wall-time stop
- **WHEN** each is fed to the gate's parse, the run class, the harness verdict, the train class and `Verdict.classify/1`
- **THEN** all five give the hostname red `code` and the others `harness`

#### Scenario: unread memory pressure is the harness's {#coding-loop/FR-10398/S2}
- **GIVEN** a train red of 21 timeouts over 7 files in 4 shards with no pressure reading
- **WHEN** every classifier reads it
- **THEN** each gives `harness`

#### Scenario: one module classifies {#coding-loop/FR-10398/S3}
- **GIVEN** the modules `gate`, `gate_class`, `harness_verdict`, `harness_class` and `verdict`
- **WHEN** their definitions are scanned
- **THEN** only `Lagrange.Loop.Verdict` defines `classify` and `harness?`

#### Scenario: a ceiling halt at the seat's share is harness {#coding-loop/FR-10398/S4}
- **GIVEN** a train halt with status 137 and the ceiling line under pressure 48%
- **WHEN** the queue classes it
- **THEN** the class is `harness` and one rerun is queued

#### Scenario: a run the host ended for memory is run again {#coding-loop/FR-10398/S5}
- **GIVEN** a gate log with a failing test and then the line of `deployment/FR-12307`
- **WHEN** the gate's parse and `Verdict.classify/1` read it
- **THEN** both give `harness`, and no finding is kept

### Requirement: `coding-loop/FR-10399` - a diff verdict holds for its tree and base only

The `readonly` step SHALL fail, never pass, where git cannot read the checkout, naming git's answer. A recorded `precommit` verdict SHALL carry `fork`, the base input (`Gatehouse.Base.inputs/1`) it judged, and SHALL be reused only where the reader's base input is the same; a row without `fork` stands.

#### Scenario: an unreadable checkout fails readonly {#coding-loop/FR-10399/S1}
- **GIVEN** a branch that edits a read-only path, and a `.git` file naming a missing directory
- **WHEN** an agent runs `readonly`
- **THEN** the step fails with "cannot read the git checkout"

#### Scenario: a pass on another fork is no verdict {#coding-loop/FR-10399/S2}
- **GIVEN** a precommit pass recorded on tree `t1` against `main`
- **WHEN** the verdict of `t1` is read against a base whose fork differs
- **THEN** no verdict is returned

### Requirement: `coding-loop/FR-1590` - a red of memory thrash is classed harness and skips the culprit search

A red train run whose failures are all ExUnit timeouts or `DBConnection` checkout errors, over at least 3 shards and 5 test files, while the seat's memory pressure (`full avg60`) over the run's last 10 minutes was at or over the `harness_pressure` bound (30% when unset), SHALL be classed `harness`. The culprit search SHALL NOT run for it. It SHALL be rerun once after the seat is admitted again, recorded with its failure counts and the pressure reading, and its entries SHALL NOT be held. A run with a failure that is neither a timeout nor a checkout error SHALL keep its `real` class.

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

#### Scenario: a second harness red is held for a person {#coding-loop/FR-1590/S5}
- **GIVEN** the rerun of S1 ending harness again
- **WHEN** the queue judges it
- **THEN** it is held with the evidence and no third run is queued

### Requirement: `coding-loop/FR-361` - a green main is staged from its verdict

When a green prepush verdict row lands for the main of a row that sets
`serve:` and `staging: [deploy: ARGV]`, and the row holds no `staging` hold,
the host SHALL run the row's deploy command once for that commit, whether or
not the row is watched, and append the deploy's verdict row. A failed deploy
SHALL set the `staging` hold and open an item naming the commit and the log.
A green row for a commit older than the one staged SHALL deploy nothing.

#### Scenario: RESHER main goes green {#coding-loop/FR-361/S1}
- **GIVEN** the RESHER row with `watch: false`, `serve:` and a deploy command, and a green prepush row for main at C
- **WHEN** the row lands
- **THEN** the deploy runs once for C, and a green `serve` verdict row names C

#### Scenario: a failed deploy {#coding-loop/FR-361/S2}
- **GIVEN** a deploy that rolls back because the release did not answer its probe
- **WHEN** it ends
- **THEN** the `staging` hold is set, an item names C and the log, and the next green row deploys nothing until the hold is lifted

#### Scenario: an older green {#coding-loop/FR-361/S3}
- **GIVEN** staging serving C2, and a late green row for C1, an ancestor of C2
- **WHEN** the row lands
- **THEN** nothing is deployed

### Requirement: `coding-loop/FR-148` - the loop reports the machine's readiness before work starts

`mix lagrange.loop doctor` SHALL run, without a change, each start check
that needs no change (the base ref, the tools on `PATH`, the coder's
environment, the loop's database) and the agent CLI's sign-in, SHALL
print one line per check naming the failure and the command that fixes
it, and SHALL exit non-zero when any check fails. A sign-in the agent
cannot report SHALL print as unknown and SHALL NOT fail. `mix
lagrange.loop run` SHALL refuse to start a change that holds an unticked
task needing the signed-in CLI while the CLI reports signed out, naming
those tasks.

#### Scenario: a signed-out CLI is reported up front {#coding-loop/FR-148/S1}
- **GIVEN** a fixture product whose agent reports signed out and whose other checks pass
- **WHEN** a person runs `mix lagrange.loop doctor`
- **THEN** it exits non-zero, the sign-in line says signed out and names the sign-in command, and every other line says ok

#### Scenario: unknown sign-in does not block {#coding-loop/FR-148/S2}
- **GIVEN** the fixture of S1 with an agent that cannot report sign-in
- **WHEN** a person runs `mix lagrange.loop doctor`
- **THEN** it exits 0 and the sign-in line says unknown

#### Scenario: run refuses a change that needs the CLI {#coding-loop/FR-148/S3}
- **GIVEN** the fixture of S1 and a change with an unticked task that runs `mix test.live`
- **WHEN** `mix lagrange.loop run` starts the change
- **THEN** it refuses before building a worktree, naming the task and the sign-in

### Requirement: `coding-loop/FR-955` - a lane's hand-back record carries what its landing needs

The hand-back record of `coding-loop/FR-153` SHALL hold a `landing` section with `status` (`done`, or `failed` with its cause), `tip` (the pushed head and the sha the remote returned for the lane branch), `accept` (each person accept script the lane prepared, by path, and whether it ran), `queue` (the enqueue options: change, rehearse list, approve list, priority and repository) and `supersedes` (branches or queue entries it replaces). `mix gatehouse.lane.note` SHALL set each field with the kinds `status`, `accept`, `queue` and `supersedes`. `mix gatehouse.land enqueue --from-handback PATH` SHALL refuse a record whose status is `failed` or whose tip the remote does not hold, naming why, and otherwise SHALL queue the branch with the recorded options and supersede the named entries.

#### Scenario: a done lane queues from its record {#coding-loop/FR-955/S1}
- **GIVEN** a lane record with status `done`, a tip the remote holds, `queue` naming one rehearse change and `supersedes` naming one queued entry
- **WHEN** `mix gatehouse.land enqueue --from-handback PATH` runs
- **THEN** the branch is queued with that rehearse change and the named entry is superseded with the reason naming the record

#### Scenario: a failed lane is refused {#coding-loop/FR-955/S2}
- **GIVEN** a lane record with status `failed` and the cause `gate red on registries`
- **WHEN** the same command runs
- **THEN** nothing is queued and the refusal names the cause

#### Scenario: an unpushed tip is refused {#coding-loop/FR-955/S3}
- **GIVEN** a lane record whose tip differs from the sha the remote holds for its branch
- **WHEN** the same command runs
- **THEN** nothing is queued and the refusal names both shas

### Requirement: `coding-loop/FR-570` - every failed loop is retried for a transient cause or parked with a question

At the first tick after a loop ends `failed` that no rule of
`coding-loop/FR-273`, `coding-loop/FR-325`, `coding-loop/FR-385` or
`coding-loop/FR-476` takes, the watch SHALL give the loop one class from its
recorded events: `transient` when it ended on an OOM kill or a signal, a turn
or unit timeout, a harness fault, a gate that ended on the environment or on
load, a preflight refusal with exit 75, or a fault the platform attributes to
the host (`coding-loop/FR-499`), or when the platform ended it and no work of
the change failed; `unrecorded` when no event names a cause; `merits` otherwise
(`coding-loop/FR-12496`). A `transient` loop SHALL
start again from its branch, under the usual limits, claims and holds, after a
backoff of 10 minutes that doubles with each retry up to 60 minutes, at most
`health: [failed_retries:]` times (default 2) per change and class. A `merits`
loop, or a `transient` one past its retries, SHALL be parked with one inbox
item addressed to the orchestrator that names the change, the class, the
first line of the last error, the changes waiting on it, and a recommended
answer: `mix lagrange.loop run CHANGE --from RUN` for `transient`, an SCR or a
task edit for `merits`. An `unrecorded` loop SHALL start again once, as a
`transient` one, and then be parked as a platform fault. A failed loop SHALL never be left with neither a
pending retry nor an open item. A change whose newest loop ended `failed` or
`stalled` past its retries (`coding-loop/FR-665`, `coding-loop/FR-478`) SHALL
keep its item and SHALL start again from that loop's branch once the base
moves past that loop's commit (a pin raise moves it too), with no hand-back
(`coding-loop/FR-609`), under the ceiling below. Over every path that starts
a change whose newest loop ended `failed` or `stalled` (this rule, `coding-loop/FR-273`,
`coding-loop/FR-325`, `coding-loop/FR-385`, `coding-loop/FR-476` and a
tick's fresh start of an approved change), the watch SHALL start at most
`failed_retries` plus one loops of that change in any 24 hours; past that
ceiling it SHALL start none of them by any path, and SHALL park the change
with the one item above, naming the count, until the item is answered.

#### Scenario: a timed-out turn is retried after its backoff {#coding-loop/FR-570/S1}
- **GIVEN** change `c` whose loop ended `failed` with a `harness_fault` event whose reason is a turn timeout and no hold, and `failed_retries` 2
- **WHEN** the watch ticks at once and again 11 minutes later
- **THEN** the first tick starts nothing and the second starts `c` from the failed loop's branch, recording retry 1 of 2 with the class `transient`

#### Scenario: a crash on merits asks once {#coding-loop/FR-570/S2}
- **GIVEN** change `d` whose loop ended `failed` with a `crashed` event of class `change` and two changes that depend on `d`
- **WHEN** the watch ticks twice
- **THEN** `d` is not started, and one orchestrator item names `d`, the class `merits`, the error's first line and both dependants, and the second tick adds no item

#### Scenario: retries run out and the change is parked {#coding-loop/FR-570/S3}
- **GIVEN** change `e` with two `transient` retries, each ended `failed` on an OOM kill
- **WHEN** the watch ticks after the second retry ends
- **THEN** `e` is not started again and one orchestrator item names `e`, `transient`, the count 2 and the command `mix lagrange.loop run e --from RUN`

#### Scenario: a loop that fails at every start stops at the daily ceiling {#coding-loop/FR-570/S4}
- **GIVEN** change `f` whose every loop ends `failed` within a minute of its start, alternately on a harness fault whose hold lifts at once (`coding-loop/FR-385`) and on an orphaned unit (`coding-loop/FR-273`), and `failed_retries` 2
- **WHEN** the watch ticks every minute for 24 hours
- **THEN** at most 3 loops of `f` start in those 24 hours, and one orchestrator item names `f` and the count 3, and no later tick starts `f` until the item is answered

#### Scenario: a change past its retries comes back on a moved base {#coding-loop/FR-570/S5}
- **GIVEN** change `h` whose three newest loops failed on their merits with `failed_retries: 2`, and change `s` whose three newest loops stalled on one task with one finding with `stall_retries: 2`, all at the base's head
- **WHEN** the watch ticks, then main moves past those loops' commit and the watch ticks again
- **THEN** the first tick starts neither and keeps each one's person item, and the second starts both from their newest loops' branches with no `handed_back` event

### Requirement: `coding-loop/FR-571` - a failed change's wait line and the metrics say what happens next

The wait line of a failed change, in its own entry and in its dependants',
SHALL read `failed (CLASS); retries at TIME (retry N of M)` while a retry is
pending and `failed (CLASS); parked, item ID` once parked, in place of "the
watch does not start it again". `mix lagrange.loop metrics` SHALL show per day
the failed loops by class, the retries that converged, and the failed loops
with neither a pending retry nor an open item, and `status` SHALL print a
`warning:` line when that last count is above 0.

#### Scenario: the wait line names the pending retry {#coding-loop/FR-571/S1}
- **GIVEN** change `c` of `coding-loop/FR-570/S1` between its failure and its retry, and change `f` that depends on `c`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** `c`'s line reads `failed (transient); retries at` the retry time `(retry 1 of 2)` and `f`'s line names `c` with the same words

#### Scenario: an untriaged failure is an alarm {#coding-loop/FR-571/S2}
- **GIVEN** a loop store holding one failed loop with no retry and no open item, as the store holds after a watch from before this change
- **WHEN** `mix lagrange.loop metrics` and `mix lagrange.loop status` run before the next tick
- **THEN** `metrics` shows 1 under untriaged failures and `status` prints one `warning:` line naming the change

### Requirement: `coding-loop/FR-578` - running loops that commit nothing open one health item

Each tick, for each repository it serves, the watch SHALL count the task
commits (`closed` events that carry a commit) and the coder turns with edits
of that repository's loops over the last `loop: [health: [output_minutes:]]`
minutes (default 120). When at least one loop of the repository started
before the window began and has not ended, and no task commit of the
repository falls inside the window, the watch SHALL keep one open item of
kind `no_output`, keyed by the repository and addressed to the orchestrator.
The item SHALL name each running loop with its change, the kind of its last
event and that event's age, and the window's task starts and coder turns
with edits. When it opens the item, the watch SHALL run `on_wait` once and
write one line beginning `warning:` to its standard error; a later tick
SHALL NOT open a second item, run `on_wait` again or repeat the line. The
first tick with a task commit in the window, or with no running loop of the
repository, SHALL close the item. With `output_minutes: nil` the watch SHALL
open no `no_output` item.

#### Scenario: edits that never commit open the item {#coding-loop/FR-578/S1}
- **GIVEN** a repository with one loop started 3 hours ago that has written 6 `task_started` events and 6 `turn` events with edits and no `closed` event with a commit, and `output_minutes: 120`
- **WHEN** the watch ticks twice
- **THEN** the first tick opens one `no_output` item that names the loop, its change, its last event and the counts 6 and 6, runs `on_wait` once and writes one `warning:` line, and the second tick adds no item, no `on_wait` call and no line

#### Scenario: a young loop or a recent commit opens nothing {#coding-loop/FR-578/S2}
- **GIVEN** a repository with one loop started 90 minutes ago and no task commit, and another repository whose loop started 5 hours ago and closed a task with a commit 100 minutes ago, both with `output_minutes: 120`
- **WHEN** the watch ticks
- **THEN** neither repository has a `no_output` item

#### Scenario: a commit closes the item {#coding-loop/FR-578/S3}
- **GIVEN** an open `no_output` item for a repository whose loops wait for a warm slot
- **WHEN** a loop of that repository closes a task with a commit and the watch ticks
- **THEN** the item is closed and `on_wait` is not run again

### Requirement: `coding-loop/FR-579` - status prints each repository's output

`mix lagrange.loop status` SHALL print one line beginning `output:` for each
repository the watch serves, with the task commits in the last hour, the
task commits per hour over the last `output_minutes`, the coder turns with
edits and the task starts over that window, and the age of the repository's
last task commit, or `none` when it has none. `--json` SHALL carry the same
figures under `output`.

#### Scenario: the output line {#coding-loop/FR-579/S1}
- **GIVEN** a repository whose loops closed 4 tasks with commits in the last 2 hours, 1 of them in the last hour, the last one 20 minutes ago, with 9 coder turns with edits and 5 task starts in those 2 hours, and `output_minutes: 120`
- **WHEN** `mix lagrange.loop status` runs
- **THEN** its `output:` line reads 1 task commit in the last hour, 2.0 per hour, 9 edited turns, 5 task starts and a last commit 20 minutes ago, and `--json` holds the same numbers

### Requirement: `coding-loop/FR-580` - the host channel hears a no-output item while runs are in flight

The idle-red alarm (`coding-loop/FR-356`) SHALL treat an open `no_output`
item as standing whether or not a run is in flight or the repository is
otherwise busy, and SHALL send it through the host's alert channel once when
it is first seen and then once an hour while it stays open. Every other item
SHALL keep the idle rule of `coding-loop/FR-356`.

#### Scenario: an alert while loops run {#coding-loop/FR-580/S1}
- **GIVEN** an open `no_output` item for a repository with a run in flight, and an open `stall` item of another kind for the same repository
- **WHEN** the alarm checks now and again 30 and 61 minutes later
- **THEN** the injected sender is called for the `no_output` item at the first and the third check only, and never for the other item

### Requirement: `coding-loop/FR-586` - a loop that waits for a slot names the holders and stops at a deadline

A loop that finds its pool full SHALL record a `slot_wait` run event and
SHALL print one line naming the pool, its size and each holder: the
holder's loop id, change and outcome, and, when a parked run keeps it,
that run and the first line of its ask. It SHALL record and print again
only when the set of holders changes. When no slot is free after
`loop: [slot_wait_minutes:]` (default 30), the loop SHALL end `stalled`
with a `slot_timeout` event, SHALL take no worktree, and SHALL record
the stall's cause as not the task's own (`coding-loop/FR-442`), so the
watch starts the change again once a slot is free. A run whose change is
not on the base yet, a repair started from its own branch, SHALL wait with
no deadline, since the watch cannot start it again.

#### Scenario: a full pool is named {#coding-loop/FR-586/S1}
- **GIVEN** a pool of 2 slots, one held by a loop with a `waiting` run and one by a running loop
- **WHEN** a third loop starts on the pool
- **THEN** one `slot_wait` event and one printed line name both holders, the waiting run and the first line of its ask, and no second line is printed while the holders stay the same

#### Scenario: the wait ends at the deadline {#coding-loop/FR-586/S2}
- **GIVEN** the full pool of S1 and `slot_wait_minutes` of 1 with a stubbed clock
- **WHEN** a minute passes with no slot free
- **THEN** the loop ends `stalled` with a `slot_timeout` event, its row has no worktree, its cause is recorded as not the task's own, and the watch starts the change on the next tick after a slot is free

#### Scenario: a repair waits past the deadline {#coding-loop/FR-586/S3}
- **GIVEN** the full pool of S1, `slot_wait_minutes` of 1 and a run started from `repair/r`, whose change is not on the base
- **WHEN** five minutes pass and a slot becomes free
- **THEN** the run takes the slot and works its first task, and no `slot_timeout` event is recorded

### Requirement: `coding-loop/FR-587` - a parked loop returns its slot and an answer takes one

When a loop ends, parks or is collected by `Gc` with a `waiting` or
`stalled` task run in a slot of a pool, it SHALL first keep the slot's
uncommitted changes under the run's kept ref, and SHALL then return the
slot, detached at the base with its owner removed, recording a
`slot_returned` event that names the run and the ref. Its branches and
kept refs SHALL remain. When `mix lagrange.loop answer` or the watch's
delivery of a decision (`coding-loop/FR-462`) resumes a run whose loop
holds no slot, it SHALL take a slot of the pool, waiting as
`coding-loop/FR-586` states, SHALL switch it to the run's branch, else a
branch of that name at the parent of the kept ref, else the base, in the
order of `coding-loop/FR-375`, SHALL put the kept diff back, and SHALL
record the slot's path on the loop and in a `worktree_restored` event.
An answer SHALL NOT run in a slot whose owner is another loop. When the
wait for a slot ends at its deadline, the run SHALL stay `waiting` with
its answer kept for the watch to deliver.

#### Scenario: a park returns the slot {#coding-loop/FR-587/S1}
- **GIVEN** a loop in a slot whose task run parks `waiting` with one uncommitted file
- **WHEN** the loop ends
- **THEN** the kept ref holds the file, the slot is free and detached at the base, the run's branch remains and a `slot_returned` event names the run and the ref

#### Scenario: an answer takes another slot {#coding-loop/FR-587/S2}
- **GIVEN** the run of S1 whose old slot another loop now holds and a second free slot
- **WHEN** a person runs `mix lagrange.loop answer` on it
- **THEN** the answer's turn runs in the free slot on the run's branch with the kept file restored, the loop records the new path, and the other loop's slot is unchanged

#### Scenario: an answer into a full pool waits {#coding-loop/FR-587/S3}
- **GIVEN** the run of S1 and a pool with no free slot, with `slot_wait_minutes` of 1 and a stubbed clock
- **WHEN** an answer is given and a minute passes
- **THEN** no turn runs, the run is `waiting` with the answer kept, and the watch delivers it once a slot is free

### Requirement: `coding-loop/FR-588` - the watch counts loops that hold a slot and starts none into a full pool

Toward the machine's limit of loops the watch SHALL count only live
loops that hold a worktree: a plain worktree, or a slot whose owner names
the loop. It SHALL list live loops waiting for a slot apart, as `waiting
for a slot`, in `status` and in its decision. For a repository whose
profile gives a pool, the watch SHALL start no code loop while the pool
has no free slot, and each startable change SHALL wait with the reason
`no free slot of <pool>: <n> held by parked loops (<ids>), <m> by
running loops`.

#### Scenario: slot waiters do not fill the limit {#coding-loop/FR-588/S1}
- **GIVEN** a machine limit of 2, one live loop holding a slot, one live loop waiting for a slot and a free slot
- **WHEN** the watch ticks with a startable change
- **THEN** the change starts and the waiting loop is listed as `waiting for a slot`

#### Scenario: a full pool starts nothing {#coding-loop/FR-588/S2}
- **GIVEN** a pool of 2 slots held by one parked loop and one running loop, and room under the machine limit
- **WHEN** the watch ticks with a startable change
- **THEN** nothing starts and the change waits with `no free slot of` the pool, `1 held by parked loops` with the parked loop's id and `1 by running loops`

### Requirement: `coding-loop/FR-449` - finished loops free their slot and worktree, parked runs keep their work

`Gc` SHALL return the slot of a loop that has ended and SHALL remove a
worktree that no task run names. A loop with a `waiting` or `stalled` task
run SHALL keep a plain worktree (`coding-loop/FR-374`); in a slot it SHALL
keep its work under the run's kept ref and its branches and SHALL return
the slot (`coding-loop/FR-587`). The watch SHALL report a slot held longer
than the loop's maximum age. `gc --dry-run` SHALL list what it would
return or remove.

#### Scenario: an ended loop frees its slot {#coding-loop/FR-449/S1}
- **GIVEN** a slot held by an ended loop with no waiting run
- **WHEN** `Gc` runs
- **THEN** the slot is free and detached at the base

#### Scenario: a parked run's slot goes back and its work stays {#coding-loop/FR-449/S2}
- **GIVEN** an ended loop with a `waiting` run in a slot with uncommitted changes
- **WHEN** `Gc` runs
- **THEN** the run's kept ref holds the changes, its branch remains, the run is still `waiting`, and the slot is free and detached at the base

### Requirement: `coding-loop/FR-12299` - a change its branch archived resumes at its landing

When a change starts from its own loop branch and that branch holds the change
only in the OpenSpec archive, the start checks SHALL NOT validate it, and the
run SHALL resume at the step that is left, its landing on the current base. A
change its branch neither holds nor archived SHALL be refused as before.

#### Scenario: an archived branch lands on the moved base {#coding-loop/FR-12299/S1}
- **GIVEN** a change whose branch finished and archived it, never landed, and a base that moved since
- **WHEN** the change starts again from that branch
- **THEN** the start is not refused, no coder turn runs, and the base holds the archived change and its own later commit

#### Scenario: a change its branch lost is refused {#coding-loop/FR-12299/S2}
- **GIVEN** a branch that holds the change neither open nor archived
- **WHEN** the change starts from that branch
- **THEN** the start is refused with the validation's reason

### Requirement: `coding-loop/FR-12300` - only its holder takes a slot's tree away

No sweep, rehearsal or placement SHALL remove the working tree of a slot that a
live run holds. A git call that fails SHALL NOT be read as "not placed": a slot
that is there and that git cannot read SHALL be held as broken with its files,
and the run SHALL take another slot. A rehearsal SHALL take no slot of its
caller's pool. The worktree prune SHALL keep every slot of a loop's pool.

#### Scenario: a failed git removes no slot {#coding-loop/FR-12300/S1}
- **GIVEN** a free, placed slot at which git fails
- **WHEN** a run takes it
- **THEN** its files stay, it is held as broken, and the run gets the next slot

#### Scenario: a rehearsal keeps out of the pool {#coding-loop/FR-12300/S2}
- **GIVEN** a host profile with a warm slot pool
- **WHEN** a change is rehearsed under that profile
- **THEN** the rehearsal converges and the pool holds no slot of it

#### Scenario: the prune keeps a landed clean slot {#coding-loop/FR-12300/S3}
- **GIVEN** a clean worktree on a landed branch in a directory with the pool's `POOL` marker
- **WHEN** finished worktrees are pruned
- **THEN** it is kept and named as a slot of a loop's pool

### Requirement: `coding-loop/FR-12301` - a run whose tree is gone goes on in a new one

When the working tree of a live run is gone before a task, the run SHALL get a
new one on the branch of its change, record a `worktree_replaced` event with
the lost and the new path, and go on. A crash of a git call in a tree that is
gone SHALL be the platform's, so it counts as no merits failure of a change.

#### Scenario: a slot removed between two tasks {#coding-loop/FR-12301/S1}
- **GIVEN** a run in a warm slot with one of two tasks done
- **WHEN** the slot's tree or its git directory is removed
- **THEN** the second task runs in a new tree, the branch holds the work of both, and the run converges

#### Scenario: a crash in a tree that is gone {#coding-loop/FR-12301/S2}
- **GIVEN** a git call whose working tree is gone or is no repository
- **WHEN** it crashes the run
- **THEN** the class of the crash is `platform`

### Requirement: `coding-loop/FR-9333` - a loop turn asks the host's one decision

Beside the swap check of `coding-loop/FR-1922`, `Lagrange.Loop.Room.check/1`
SHALL ask `Gatehouse.HeavyRun.Room` for a `turn` ranked as product work and
wait while it answers a reason, the reason in the turn's hold.

#### Scenario: a host without an idle core holds a turn the swap lets in {#coding-loop/FR-9333/S1}
- **GIVEN** no swap growth and 0.6 idle cores of 64, or a live class 1 waiter
- **WHEN** a turn asks for room
- **THEN** it waits naming the idle cores, or `behind` the waiter; it starts on a quiet host, and at CPU pressure 32.45 with cores idle

### Requirement: `coding-loop/FR-10236` - the loop store has the indexes its reads use and sheds what no reader needs

The loop store SHALL carry an index for each filter its read actions use on
`events`, `holds`, `task_runs`, `loops` and `items`, created by a migration that
is a no-op where the index exists. Once per UTC day the watch tick SHALL remove,
in the database, the events older than 14 days that no waiting, running or
stalled run owns and that are no cause of a failed loop whose change has not
converged since (`coding-loop/FR-12496`), the items closed over 7 days ago (a
digest item stays, it keeps its commit single) and the holds lifted over 14 days ago.

#### Scenario: the hot reads scan an index {#coding-loop/FR-10236/S1}
- **GIVEN** the loop store after its migrations, with `enable_seqscan` off
- **WHEN** the plan of each hot read of events, holds, task runs, loops and items is asked
- **THEN** every plan names an index scan and every named index exists in `pg_indexes`

#### Scenario: the daily tick prunes the windows {#coding-loop/FR-10236/S2}
- **GIVEN** an event 20 days old, one 3 days old, one 20 days old of a waiting run, an item closed 8 days ago, a digest closed 8 days ago and a hold lifted 15 days ago
- **WHEN** the tick prunes twice on the same UTC day
- **THEN** the first prune removes the old event, the closed item and the hold and keeps the others, and the second does nothing

### Requirement: `coding-loop/FR-2048` - a turn the agent never ran is a harness fault, retried once in a fresh session

A coder turn that reports no output tokens, no tool call and no spend, or
whose delivery process exited non-zero before the agent answered, SHALL be
recorded as a `harness_fault` event with class `empty_turn`, naming the
session, the account and the last error line of the delivery log, and
SHALL NOT be recorded as a `stalled` verdict. After the first such turn of
a task the runner SHALL call the task once in a fresh session whose prompt
carries the run's handoff or closing note. After a second such turn of the
same task the runner SHALL park the run on a harness ask and SHALL open or
update one alert per loop host and class `empty_turn`. Neither turn SHALL
count in the stream breaker's window.

#### Scenario: an empty resumed turn retries in a fresh session {#coding-loop/FR-2048/S1}
- **GIVEN** a parked run answered, and a scripted agent whose resumed call returns no output, no tool call and no spend, then a fresh call that edits `lib/app.ex` and closes
- **WHEN** the runner delivers the answer
- **THEN** a `harness_fault` event with class `empty_turn` is recorded, no `stalled` verdict is recorded, the second call carries no resume and its prompt holds the run's handoff, and the task closes

#### Scenario: two empty turns park the run and open one alert {#coding-loop/FR-2048/S2}
- **GIVEN** a scripted agent whose resumed and fresh calls both return no output, and a second run on the same host whose calls do the same
- **WHEN** the runner delivers both answers
- **THEN** each run waits on an ask that starts "the agent did not run", no third call is made, and exactly one open alert names the host and class `empty_turn`

#### Scenario: a delivery that exits before the agent is the same fault {#coding-loop/FR-2048/S3}
- **GIVEN** a delivery whose agent command exits with status 1 after printing "** (Mix) Can't continue due to errors on dependencies"
- **WHEN** the runner records the turn
- **THEN** the `harness_fault` event's data holds that line and the verdict is not `stalled`

#### Scenario: an empty turn leaves the stream window {#coding-loop/FR-2048/S4}
- **GIVEN** a stream with `cost_window` 10, nine closed tasks and four runs whose only turns were empty
- **WHEN** the watch checks the stream breaker with `park_ceiling` 0.3
- **THEN** no `stream:` hold is placed

### Requirement: `coding-loop/FR-1925` - every gate run carries its class and cause, and the loop reports gate time by class

The runner SHALL record on each `gate_run` event a `class`, one of `green`, `defect`, `lint`, `flaky` and `harness`, and a `cause`, a token from a closed list, derived from the gate's exit, step results and log by ordered rules where the first matching rule wins. A run whose gate exited 0 SHALL be `green` whatever its first check reported. A red whose failed tests half or more timed out SHALL be `harness` with cause `load-timeouts`. A red whose only failed steps run no tests SHALL be `lint` with the step named as its cause. A red whose failed tests all failed in gate runs of other changes in the window SHALL be `flaky` with the tests named. `mix lagrange.loop metrics --gate-time [--days N] [--json]` SHALL print, read-only, per day the hours of each class and cause, the hours of runs on the tree and base that the change's previous run of the same gate already judged, and the 20 failing tests seen in the most distinct changes with their run and timeout counts.

#### Scenario: a gate that passed on its overload rerun is green {#coding-loop/FR-1925/S1}
- **GIVEN** a fixture gate result with exit 0 whose first check failed the step `precommit` over the load ceiling and whose log reads "passed on check-178"
- **WHEN** the runner records the `gate_run` event
- **THEN** the event's `class` is `green`, where `outcome` alone reads `red_agent` on the base

#### Scenario: failed tests that timed out at load are a harness red {#coding-loop/FR-1925/S2}
- **GIVEN** a fixture gate log whose two failed tests each show `ExUnit.TimeoutError` and whose step line reads "failed at load 73.3 over ceiling 24"
- **WHEN** the runner records the `gate_run` event
- **THEN** the event's `class` is `harness` and its `cause` is `load-timeouts`

#### Scenario: a test failing in three changes is flaky, one failing in one change is a defect {#coding-loop/FR-1925/S3}
- **GIVEN** fixture events of three changes whose gate logs all fail the fixture test `t_test.exs:7`, and a fourth change whose two gate runs both fail only `u_test.exs:9`
- **WHEN** `mix lagrange.loop metrics --gate-time --json` reads them
- **THEN** the three runs are `flaky` naming `t_test.exs:7`, and both runs of the fourth change are `defect`

#### Scenario: the report sums hours per day, class and repeat {#coding-loop/FR-1925/S4}
- **GIVEN** fixture events on two days: a green run of 600 s, a lint red of 300 s, and a second run of 900 s on the same tree and base as the lint red, then a run of 400 s on that tree over a new base
- **WHEN** `mix lagrange.loop metrics --gate-time --json` runs
- **THEN** it prints each day's hours by class, 0.25 repeat hours, and writes nothing to the database

### Requirement: `coding-loop/FR-1926` - a harness red goes back to a seat, not to the coder

When a task's gate run has class `harness`, the runner SHALL start no coder turn for it. It SHALL run the same tree once more on a seat where the cause can have cleared (a seat under its load ceiling for `load-timeouts` and `admission`, a database with free connections for `db`, a ready build for `cold-build`), and SHALL go on as the rerun's class says. On a second `harness` red for the same tree, the runner SHALL park the task as `harness:<cause>` and raise one alert to the orchestrator naming the cause and both logs. A red of class `lint`, `defect` or `flaky` SHALL go to the coder as before.

#### Scenario: a load-timeout red reruns once and goes on {#coding-loop/FR-1926/S1}
- **GIVEN** a fixture loop whose task's first gate run is `harness` with cause `load-timeouts` and whose rerun on a fixture seat under its ceiling is green
- **WHEN** the runner handles the first gate run
- **THEN** no coder turn starts, the rerun runs on the same tree, and the task goes on green

#### Scenario: a second harness red parks with its cause {#coding-loop/FR-1926/S2}
- **GIVEN** a fixture loop whose task's gate run and its rerun are both `harness` with cause `db`
- **WHEN** the runner handles the rerun
- **THEN** the task parks as `harness:db`, one alert names the cause and both logs, and no coder turn starts

#### Scenario: a lint red still goes to the coder {#coding-loop/FR-1926/S3}
- **GIVEN** a fixture loop whose task's gate run is `lint` with cause `source_rules`
- **WHEN** the runner handles it
- **THEN** a coder turn starts with the findings, as on the base

### Requirement: `coding-loop/FR-1896` - an orchestrator's hold names its lift condition

`mix lagrange.loop pause` with `--by orchestrator`, on a loop, a change, a
stream or `--unprioritized`, SHALL refuse unless it carries `--lift TEXT`
(a non-blank condition in words) or an `--until-event` of
`coding-loop/FR-906`, and the refusal SHALL name both flags and place no
hold. The hold SHALL keep the lift text, and `status` SHALL print it beside
the hold. A pause `--by person` SHALL keep its optional reason and need no
lift condition.

#### Scenario: an orchestrator pause with no lift condition is refused {#coding-loop/FR-1896/S1}
- **GIVEN** a loop database with no holds
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --reason "load"` runs
- **THEN** it exits non-zero naming `--lift` and `--until-event`, and no hold exists

#### Scenario: the lift text is kept and shown {#coding-loop/FR-1896/S2}
- **WHEN** `mix lagrange.loop pause --change C --by orchestrator --lift "load below 32"` runs, then `status`
- **THEN** the hold on C stands and `status` prints `load below 32` on its line

#### Scenario: a person's pause needs none {#coding-loop/FR-1896/S3}
- **WHEN** `mix lagrange.loop pause --change C --by person` runs
- **THEN** it exits 0 and the hold stands

### Requirement: `coding-loop/FR-1897` - a print-mode agent session keeps its background work

The settings layer the loop writes for an agent session SHALL set, in its
`env`, the client's background wait ceiling for print-mode sessions
(`CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS`) to `0`, beside
`BASH_DEFAULT_TIMEOUT_MS` and `BASH_MAX_TIMEOUT_MS`, so that a session is
not stopped while a backgrounded command or sub-agent it started still
runs. A product setting that names the key SHALL win.

#### Scenario: the layer carries the ceiling {#coding-loop/FR-1897/S1}
- **WHEN** the settings layer is rendered with no product override
- **THEN** its `env` sets `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` to `0` and keeps both Bash timeouts

#### Scenario: a product override wins {#coding-loop/FR-1897/S2}
- **GIVEN** product settings that set `CLAUDE_CODE_PRINT_BG_WAIT_CEILING_MS` to `600000`
- **WHEN** the settings layer is rendered
- **THEN** its `env` carries `600000`

### Requirement: `coding-loop/FR-1898` - a plan bridge names the change that retires it

`mix lagrange.loop plan add ID --bridge TEXT` of `coding-loop/FR-876`
SHALL require `--retired-by CHANGE` naming a change directory under
`openspec/changes/` of the base that is not archived, and SHALL refuse
otherwise, naming the flag. `plan list` SHALL print the retiring change on
each bridge line and a `warning:` line for an open bridge whose retiring
change is archived on the base.

#### Scenario: a bridge with no retiring change is refused {#coding-loop/FR-1898/S1}
- **WHEN** `mix lagrange.loop plan add p1 --due 2030-01-01T00:00Z --bridge "requeue by hand"` runs
- **THEN** it exits non-zero naming `--retired-by`, and no plan item exists

#### Scenario: a bridge outliving its change is flagged {#coding-loop/FR-1898/S2}
- **GIVEN** an open bridge `p1` retired by change X, and X archived on the base
- **WHEN** `mix lagrange.loop plan list` runs
- **THEN** it prints one `warning:` line naming `p1` and X

### Requirement: `coding-loop/FR-1899` - the orchestrator brief marks silent writers

`mix lagrange.loop brief --orchestrator` and the MCP tool `brief` SHALL
print, for each person and surface that wrote a ledger entry
(`coding-loop/FR-196`, `FR-197`), the age of its last write, and SHALL
label one whose last write is older than 24 hours
`history, not a live peer`.

#### Scenario: an old writer is labelled {#coding-loop/FR-1899/S1}
- **GIVEN** ledger entries by person `a` written 3 days ago and by person `b` written 1 hour ago
- **WHEN** the orchestrator brief is printed
- **THEN** the line for `a` reads `history, not a live peer` and the line for `b` does not

### Requirement: `coding-loop/FR-1601` - the runner's gate judges the tree its commit records

The runner SHALL write everything a task commit records before the gate whose verdict that commit relies on. For a turn whose closing note closes the task (a valid note that is not partial, in a task run that is neither a plan nor a repair), the runner SHALL tick the task in `tasks.md` before the gate. After the gate it SHALL write `tasks.md` back as it was, and the tick of the close SHALL then give a committed tree equal to the gated tree. A turn that does not close the task SHALL leave the task open in the worktree and in any ref the run keeps. The stable-part commit SHALL write its subtask line before its gate. A green verdict the gate recorded on that tree, locally or routed to a seat (`coding-loop/FR-723`), SHALL be found by the commit's `pre-commit` hook under the same-tree rule of `testing/FR-1113`. No hook guard changes.

#### Scenario: a closing turn's gate judges the committed tree {#coding-loop/FR-1601/S1}
- **GIVEN** a task whose turn ends with a closing note, a gate that records its green verdict on the tree it judged, and a `pre-commit` hook that passes only a tree holding a green verdict
- **WHEN** the runner gates and commits the task
- **THEN** the gated tree ticks the task, the committed tree equals the gated tree, and the hook passes the commit

#### Scenario: a turn that does not close keeps the task open {#coding-loop/FR-1601/S2}
- **GIVEN** a task whose turn ends with a closing note and a gate that ends `environment`
- **WHEN** the runner parks the run
- **THEN** the kept ref and the worktree hold the task unticked

#### Scenario: a stable part's gate judges the committed tree {#coding-loop/FR-1601/S3}
- **GIVEN** a partial note that names a stable file
- **WHEN** the runner gates and commits the stable part
- **THEN** the stable-part commit's tree equals a tree its gate judged, the subtask line included

### Requirement: `coding-loop/FR-881` - the watch rebuilds the loop's own local-only commits on the mirror

When `Git.fetch_base/2` finds the local base diverged from its upstream and
every local-only commit was written by the loop runner's identity, the
watch SHALL, within the same tick: keep the local tip under
`refs/loop/diverged/<UTC time>`, move the local base to the upstream
commit, and put the local-only commits, cherry-picked in order onto the
upstream, on a land branch that lands through the loop's land path. It
SHALL record a `base_healed` event naming the old tip, the upstream
commit and the land branch.

#### Scenario: runner commits are rebuilt and the base follows the mirror {#coding-loop/FR-881/S1}
- **GIVEN** a scratch repository whose local `main` holds 2 runner commits the upstream lacks and whose upstream holds 3 commits the local lacks
- **WHEN** the watch ticks
- **THEN** local `main` equals the upstream commit, `refs/loop/diverged/*` names the old tip, a land branch holds the 2 commits on the upstream, and a `base_healed` event is recorded

#### Scenario: the old tip is never lost {#coding-loop/FR-881/S2}
- **GIVEN** the repository of S1
- **WHEN** the watch heals it and the land branch is then deleted
- **THEN** `git cat-file -e` of the old tip still succeeds through the kept ref

### Requirement: `coding-loop/FR-882` - no run starts on a stale diverged base

While the local base is diverged and not yet healed, a run the watch
starts SHALL take the upstream commit as its base, and its `loop_started`
event SHALL name both the local and the upstream commit.

#### Scenario: a run started during a divergence takes the upstream {#coding-loop/FR-882/S1}
- **GIVEN** a diverged base the watch cannot heal (a local commit by another author)
- **WHEN** the watch starts a run
- **THEN** the run's worktree is based on the upstream commit and its `loop_started` event holds `local` and `upstream`

### Requirement: `coding-loop/FR-883` - a divergence the watch cannot heal goes to a person with its age

A divergence with a local-only commit the runner did not write, or whose
land branch conflicts, SHALL open one `diverged` item for the person, not
the orchestrator, naming each local-only commit with its author and the
divergence's age in hours; the watch SHALL revise its reason each hour
with the age and SHALL close it once the base no longer diverges.

#### Scenario: a person's commit keeps the base and asks the person {#coding-loop/FR-883/S1}
- **GIVEN** a diverged base with one local commit by a person
- **WHEN** the watch ticks twice, an hour apart
- **THEN** one open `diverged` item is addressed to the person, names the commit and its author, and its reason says `1 h` after the second tick

#### Scenario: the item closes when the base is healed {#coding-loop/FR-883/S2}
- **GIVEN** the item of S1
- **WHEN** the local commit reaches the upstream and the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-10460` - A hold's bound has a database default

The loop store SHALL give `holds.until` the database default `now() + interval '7 days'`, so a writer on an older pin
that does not set `until` still places a hold; the resource SHALL keep `until` required.

#### Scenario: The holds bound carries a default {#coding-loop/FR-10460/S1}
- **GIVEN** the loop store migrations
- **WHEN** they are read in order
- **THEN** a migration gives `holds.until` a default

### Requirement: `coding-loop/FR-10462` - Shared store migrations keep older pins writing

A loop store migration whose forward body adds or modifies a column of an existing table to `null: false` without a
`default:` SHALL be refused, unless the same or a later migration gives that column a default, or the file carries
`# every pin writes: REASON` naming why every running pin already writes it.

#### Scenario: A NOT NULL without a default is refused {#coding-loop/FR-10462/S1}
- **GIVEN** a migration with `alter table(:holds) do modify(:until, :utc_datetime_usec, null: false) end` in `up/0`
- **WHEN** no migration gives `holds.until` a default and the file has no marker
- **THEN** the store's test fails naming the file, `holds` and `until`

### Requirement: `coding-loop/FR-1890` - a hotfix sharing no path with a train in flight keeps the flight

When main moves by a hotfix whose changed paths meet no path of any entry of a train in flight, the queue SHALL merge the new main into the flight and keep gating it, and SHALL write one land-log row `flight_kept` naming the old and new base. On any shared path, a failed merge or a path read that fails, the queue SHALL requeue the train with the reason `base moved`.

#### Scenario: a disjoint hotfix keeps the flight {#coding-loop/FR-1890/S1}
- **GIVEN** a train whose entries change `lib/a.ex`, and a hotfix that adds only `openspec/changes/x/proposal.md`
- **WHEN** main moves and the queue decides
- **THEN** the flight holds a merge of the new main, it is not requeued, and the land log has one `flight_kept` row

#### Scenario: a shared path requeues {#coding-loop/FR-1890/S2}
- **GIVEN** the same train and a hotfix that changes `lib/a.ex`
- **WHEN** main moves and the queue decides
- **THEN** the train is requeued with the reason `base moved`

#### Scenario: a failed merge requeues {#coding-loop/FR-1890/S3}
- **GIVEN** a disjoint hotfix whose merge into the flight fails
- **WHEN** the queue decides
- **THEN** the merge is aborted and the train is requeued with the reason `base moved`

### Requirement: `coding-loop/FR-10008` - a stopped loop's kept claim holds its change and no lock

When the watch's own claim on a change stays held because the change's
newest code loop was stopped (`coding-loop/FR-395`, `coding-loop/FR-397`)
and no live loop runs the change, the watch SHALL, on each tick, refresh
that claim with no locks before it reads the live claims. The change
itself SHALL still wait on the kept claim until it is released, and
another change whose `path:`, `req:` or contract locks overlap the locks
the claim held SHALL NOT wait on them (`coding-loop/FR-403`). A claim of
a live loop SHALL keep its locks. Before it reads the keys of
`coding-loop/FR-293`, each tick SHALL give back every key whose loop ended
with an outcome other than `waiting`, and record one `key_given_back` event
naming the change and the loop.

#### Scenario: a kept claim does not block other changes {#coding-loop/FR-10008/S1}
- **GIVEN** approved changes C, with a task naming `lib/c.ex`, and D, with a task naming `lib/d.ex`, C's newest code loop stopped and the watch's claim on C held with the lock `path:lib`
- **WHEN** the watch ticks
- **THEN** D starts, C waits on the kept claim naming `release --force C`, and C's claim holds no lock

#### Scenario: an ended loop's key is given back {#coding-loop/FR-10008/S2}
- **GIVEN** approved change C and a key on C whose loop ended `refused`
- **WHEN** the watch ticks
- **THEN** C starts, the key is gone and one `key_given_back` event names C and that loop

### Requirement: `coding-loop/FR-10009` - the stall warning names why the waiting changes wait

The `warning:` line the watch writes when it opens a `stall` item
(`coding-loop/FR-272`) SHALL be followed by one line per reason the
waiting changes wait, most changes first and then by reason, at most 10:
the number of changes, the reason, and the first three changes with the
number of the others. A change that waits with no reason SHALL count
under `no reason recorded`. When more than 10 reasons stand, a last line
SHALL give the number of the others.

#### Scenario: twelve reasons over eighteen changes {#coding-loop/FR-10009/S1}
- **GIVEN** 18 waiting changes: 5 on one path lock, 2 on no free slot, 1 with no reason and 10 with a reason each, and a tick stalled past `stall_minutes`
- **WHEN** the watch opens the `stall` item
- **THEN** the warning names 18 changes, its next lines read `5 waiting on the path lock of lib: lock-1, lock-2, lock-3 and 2 more` and `2 no free slot: slot-1, slot-2`, it holds 10 reason lines with `1 no reason recorded: bare`, and its last line reads `and 3 more reasons`

### Requirement: `coding-loop/FR-1906` - a daily metrics review runs on the loop host

`mix lagrange.loop review --daily` SHALL start one reviewer agent session for the loop repository, with a prompt that names each input figure and the command that reads it: slot prepare median and warm hit rate of the last 24 hours, slots that built dependency apps after their seed copy, green age, red share per gate step, merges whose subject holds `without the gate`, open `probe:` and `recur:` alerts, and landed tasks with tokens per landed task. The session SHALL write `_loop/reviews/daily/DATE.md` of at most 60 lines, each figure with its value of the day before and its 7-day median, or `no source`. It SHALL write at most 2 changes with status `draft`, each citing the report, on a branch `review/daily-DATE`, and SHALL open one inbox item for the orchestrator naming the report and the branch. It SHALL NOT approve a change or edit an approved file. The `loop_host` role SHALL run it from a timer each day at 05:30 UTC. The health pass SHALL find `review:missed:daily` when the newest daily report is older than 26 hours.

The figures SHALL also hold, for the loop repository over the last 24 hours: the minutes with no running code loop while a change waits, a change waiting from the end of its refused, failed or stalled loop until its next loop starts; the refused loops whose change has no later loop while `main` moved after the refusal; the rows of `loop_leases` whose loop has ended or whose holder process on this host is gone, each with its age; the minutes each loop held the `migration` lock; the tasks ticked against `loop: [vitals: [tasks_per_day:]]`; the lane seats whose `.git/index.lock` is older than 10 minutes; and the forward pushes running longer than 10 minutes. The review SHALL write the figures to `_loop/reviews/daily/DATE.json`, from which the next reports read the day before and the 7-day median.

Each figure past its bound SHALL be one finding with its lost minutes, or tasks, and the findings SHALL be ranked by them. A finding SHALL be matched first against the open drafts whose text names its key `review:KEY`: the session extends that draft's `## Evidence`, and else writes a new draft whose `## Metric` names the key. A new draft without `## Metric` SHALL be refused like one over the cap. A committed new draft that the steward's fixed approve rule (`coding-loop/FR-594`) holds needs no person SHALL get one `process` item for the orchestrator naming it ready to approve. The report SHALL end with the top five findings, each with its draft, the owner and the expected effect read from that draft's `## Metric`.

A change named in an earlier report's top five that has since landed SHALL be measured again by the next daily report: its figure of today against its figure on the day of that report, `met` when it went down and `missed` otherwise, and a `missed` one SHALL be said in the report.

#### Scenario: a daily review writes its report and at most two drafts {#coding-loop/FR-1906/S1}
- **GIVEN** a fixture loop repository with prepared events, a fixture verdict stream and a scripted reviewer agent that writes a report and three drafts
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the report is at `_loop/reviews/daily/DATE.md` with each named figure, the branch `review/daily-DATE` holds two drafts with status `draft`, the third is refused and named in the inbox item, and one inbox item names the report and the branch

#### Scenario: a review that edits an approved file {#coding-loop/FR-1906/S2}
- **GIVEN** a scripted reviewer agent that also edits an approved change's `proposal.md`
- **WHEN** the review ends
- **THEN** that edit is not committed, and the inbox item names the refused path

#### Scenario: a missed daily review alerts {#coding-loop/FR-1906/S3}
- **GIVEN** a newest daily report whose mtime is 27 hours old
- **WHEN** the health pass runs
- **THEN** it finds `review:missed:daily`, and a report written afterwards resolves it

#### Scenario: the daily figures name the loop repository's lost time {#coding-loop/FR-1906/S4}
- **GIVEN** a fixture loop store with two changes refused at 14:34, one started again at 19:10 and still running and the other never, while no code loop ran between and `main` moved after the refusal, a lease of the running loop, a lease of a loop that ended, a lease whose holder process on this host is gone, a loop holding the `migration` lock for 240 minutes, 2 tasks ticked against `tasks_per_day: 10`, a lane seat whose `.git/index.lock` is 17 hours old and a forward push running for 69 minutes
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the figures file and the prompt hold 276 idle minutes, 1 refused loop never retried, 2 stale leases with their ages, 240 migration lock minutes for that loop, 2 of 10 tasks, 1 refusing seat and 1 hung forward push

#### Scenario: a finding extends its open draft or writes a measured one {#coding-loop/FR-1906/S5}
- **GIVEN** an open draft whose `## Metric` names `review:idle-loops`, the idle minutes and the stale leases past their bounds, and a scripted reviewer agent that extends that draft's `## Evidence` and writes one new draft with a `## Metric` naming `review:stale-leases` and one without a `## Metric`
- **WHEN** the review ends
- **THEN** the prompt ranks the idle minutes first and names the open draft for it, the extension and the measured new draft are committed, the draft without `## Metric` is refused and named, and the report ends with the top findings, each with its draft, owner and expected effect

#### Scenario: a draft that needs no person is ready to approve {#coding-loop/FR-1906/S6}
- **GIVEN** a scripted reviewer agent that writes one `level: process` draft that the steward's approve rule holds
- **WHEN** the review ends
- **THEN** one `process` item for the orchestrator names that draft ready to approve

#### Scenario: a landed improvement is measured again {#coding-loop/FR-1906/S7}
- **GIVEN** the report of the day before naming change `retry-refused-loops` in its top five for `review:idle-loops` at 276 minutes, that change archived on the base, and today's idle minutes at 276
- **WHEN** `mix lagrange.loop review --daily` runs
- **THEN** the report says the effect of `retry-refused-loops` is `missed`, 276 against 276

### Requirement: `coding-loop/FR-1907` - a weekly architecture and test-quality review runs on the loop host

`mix gatehouse.tests.census` SHALL print, per package, the test files, the files that replace a tool boundary with a stand-in (a `cmd:`, `run:`, `send:` or `git:` option given a function, an executable the test writes, a module named `Fake` or `Stub`), the files that drive real git, mix, files or Postgres, and the files tagged `real_boundary`. `mix lagrange.loop review --weekly` SHALL start one reviewer agent session whose prompt names the last 7 daily reports, the `recur:` findings, the 10 library files with the most commits in 7 days with the census rows of their packages, and the census of the week before. It SHALL write `_loop/reviews/weekly/DATE.md` with the sections `Architecture`, `Tests` and `Process`, and at most 3 changes with status `draft` on a branch `review/weekly-DATE`, under the same rules as `coding-loop/FR-1906`. The `loop_host` role SHALL run it from a timer each Monday at 06:00 UTC. The health pass SHALL find `review:missed:weekly` when the newest weekly report is older than 8 days. The weekly review SHALL read the debt rows of the main checkout (`Gatehouse.Endings`, the rows `testing/FR-1070` warns on and those of a debt ledger where one exists) and name the five nearest due in its prompt and in the report's `Process` section, each with the open draft or open item that pays it, or `none`, which the session answers with a draft.

#### Scenario: the census counts stand-ins and real boundaries {#coding-loop/FR-1907/S1}
- **GIVEN** a fixture package with one test file passing `cmd: fn ...`, one writing an executable with `File.chmod!`, one running `System.cmd("git", ...)` and one tagged `real_boundary: :mix`
- **WHEN** `mix gatehouse.tests.census` runs
- **THEN** its row counts 4 files, 2 with a stand-in, 2 driving real tools and 1 `real_boundary`

#### Scenario: a weekly review writes three sections and at most three drafts {#coding-loop/FR-1907/S2}
- **GIVEN** seven fixture daily reports and a scripted reviewer agent that writes a report and four drafts
- **WHEN** `mix lagrange.loop review --weekly` runs
- **THEN** the report has the sections `Architecture`, `Tests` and `Process`, the branch holds three drafts and the fourth is named as refused

#### Scenario: a missed weekly review alerts {#coding-loop/FR-1907/S3}
- **GIVEN** a newest weekly report whose mtime is 9 days old
- **WHEN** the health pass runs
- **THEN** it finds `review:missed:weekly`

#### Scenario: the weekly review names the nearest debt {#coding-loop/FR-1907/S4}
- **GIVEN** a main checkout with six debt rows of different end dates, one of them named by an open draft
- **WHEN** `mix lagrange.loop review --weekly` runs
- **THEN** the prompt and the report's `Process` section name the five nearest due, the one with its draft and the others with `none`

### Requirement: `coding-loop/FR-723` - a loop task gate runs on the seat that finishes first

Before it runs a `precommit` gate without a `verify_host`, the run's check SHALL take the remote seats `Gatehouse.HeavyRun.Remote.seats/1` gives for the worktree and the report of each, and decide with `Gatehouse.HeavyRun.Route.decide/4` for the kind `mix precommit`. The local report SHALL carry the local seat's duration for `mix precommit` from its seat history, or else from its passed `precommit` gate runs. When that decision is local only because no seat knows a duration, and the local five-minute load is at or over its ceiling, the check SHALL take the remote seat under its ceiling with the most free cores. A remote choice SHALL run `mix gatehouse.remote precommit --seat NAME` in the worktree with the check's environment, and read its output and exit status as a local run's output and exit status are read (`coding-loop/FR-003`, `coding-loop/FR-525`). The gate log SHALL begin with the route line and name the seat. A green remote run whose host tree is the check's tree SHALL record an `ok` `precommit` verdict on that tree, naming the seat. A remote run that the seat refused, or whose connection was lost after it started (exit 255), SHALL run locally, with the reason kept in the log. A local precommit SHALL append its seconds and exit to the seat history as `mix precommit`. With `GATEHOUSE_LOCAL_ONLY=1`, with no seats, or with a `verify_host`, the check SHALL run as before.

#### Scenario: an overloaded loop host sends the gate to the check host {#coding-loop/FR-723/S1}
- **GIVEN** a worktree whose local seat has load 47 over ceiling 24 and no `mix precommit` duration, and a remote seat `check-178` with load 14 over ceiling 48
- **WHEN** the run's check runs `precommit` and the remote command prints the seat line and a summary line naming `test`, then exits 1
- **THEN** the remote command ran with `precommit --seat check-178`, the local gate did not run, the check failed with the finding of step `test`, and its log begins with a route line ending `-> check-178`

#### Scenario: a local-only run never asks a seat {#coding-loop/FR-723/S2}
- **GIVEN** the same seats and `GATEHOUSE_LOCAL_ONLY=1`
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs with `precommit --base main --json`, and the remote command does not run

#### Scenario: a refused remote run falls back to the local gate {#coding-loop/FR-723/S3}
- **GIVEN** the overloaded local seat of S1
- **WHEN** the remote command exits 1 without printing the seat line
- **THEN** the local gate runs, the check takes its verdict, and the log keeps the remote command's output

#### Scenario: a green remote run records the tree's verdict {#coding-loop/FR-723/S4}
- **GIVEN** the overloaded local seat of S1
- **WHEN** the remote command prints the seat line with the check's tree and exits 0
- **THEN** the check passes, and the worktree's verdicts hold an `ok` `precommit` verdict on that tree naming `check-178`

#### Scenario: an idle local seat keeps the gate {#coding-loop/FR-723/S5}
- **GIVEN** a local seat under its ceiling with a `mix precommit` duration of 600 s, and a remote seat under its own with the same duration and a transport of 60 s
- **WHEN** the run's check runs `precommit`
- **THEN** the local gate runs and the remote command does not

#### Scenario: a local precommit leaves its duration {#coding-loop/FR-723/S6}
- **GIVEN** no seat history
- **WHEN** a local `precommit` check passes
- **THEN** the seat history holds one `mix precommit` row with exit 0

### Requirement: `coding-loop/FR-1941` - the base rule takes the base's lock and keeps both sides of task and measurement files, with no ask row

When merging the base into a branch conflicts, the rule of `coding-loop/FR-364` SHALL take the base's version of a conflicted lock file (`mix.lock`, `package-lock.json`) whatever the branch did to it. It SHALL run the refetch and put what the refetch wrote to the lock into the merge commit. It SHALL keep both sides' lines of a conflicted `tasks.md` or `measurements.md` that no merge driver covers. A conflict in any other file SHALL leave the ask. A base conflict the rule merges SHALL write no `ask` row: the run starts with its `answered` event, and the `rule_answer` row is its notice.

#### Scenario: a lock both sides changed and the task and measurement files {#coding-loop/FR-1941/S1}
- **GIVEN** a branch and a base that each changed `mix.lock`, appended a task line to `tasks.md` and a line to `docs/agents/measurements.md`, with no `.gitattributes`, and a refetch that appends `dep` to the lock
- **WHEN** the rule merges the base into the branch
- **THEN** it answers with rule `lock` for `mix.lock` and `both` for the other two files, and the branch is on the merge commit, whose lock is the base's line and `dep`, whose `tasks.md` holds both task lines, and whose measurements hold both lines

#### Scenario: a conflict in another file {#coding-loop/FR-1941/S2}
- **GIVEN** a branch and a base that both changed `lib/a.ex` and `mix.lock`
- **WHEN** the rule tries the merge
- **THEN** it leaves the ask with `no rule covers lib/a.ex`, and the branch is where it was

#### Scenario: a rule merge writes a notice, not an ask {#coding-loop/FR-1941/S3}
- **GIVEN** a loop whose second task's base merge conflicts only in `docs/agents/measurements.md`
- **WHEN** the runner starts that task
- **THEN** the task runs on a merge that holds both sides' lines, the stream holds one `rule_answer` row of rule `both` and no `ask` row, and no run waits

### Requirement: `coding-loop/FR-1942` - an empty task commit on a HEAD that ticks the task closes it there

When the runner's task commit is refused with "nothing is staged", the worktree is clean and HEAD's `tasks.md` already ticks the task, the runner SHALL close the task with HEAD as its commit. It SHALL record a `rule_answered` event and a `rule_answer` row with rule `committed`, and SHALL write no ask. Any other refusal SHALL park as `coding-loop/FR-606` says.

#### Scenario: the coder committed the work and the tick itself {#coding-loop/FR-1942/S1}
- **GIVEN** a coder turn that writes the task's file, ticks the task and commits both itself
- **WHEN** the check passes and the runner commits the task
- **THEN** the run converges with the branch head as its `closed` commit, one `rule_answered` event and one `rule_answer` row name the rule `committed`, and the stream holds no `ask` row

### Requirement: `coding-loop/FR-1943` - a harness red is checked again twice, then asked once per cause

When the check after a turn ends with environment `harness`, `slot`, `not_ready` or `build_race`, the runner SHALL run the check again on the same tree, up to 2 times, before it judges the turn. The route picks the seat, and the refetch runs first for `not_ready` and `slot`. Each retry SHALL record a `harness_retry` event with its try number and write a `rule_answer` row of rule `harness_retry`, and no ask. A red past the retries SHALL park as `coding-loop/FR-525` says. Its ask SHALL end with `; retried N times; cause: NAME; answer every run of it with mix lagrange.loop answer --cause ID`, where NAME is `deps_lock`, `missing_module`, `db_42P07`, `timeout`, `seat` or the environment kind. `Lagrange.Loop.Causes` and the inbox fold SHALL read every ask of one NAME as one cause and one item, whatever its log and output.

#### Scenario: two harness reds, then green {#coding-loop/FR-1943/S1}
- **GIVEN** a check that answers a harness red twice for the turn's tree, then passes
- **WHEN** the turn ends
- **THEN** the task converges after one coder turn, with two `harness_retry` events (tries 1 and 2), two `rule_answer` rows of rule `harness_retry`, and no `ask` row

#### Scenario: a third red is one ask per cause {#coding-loop/FR-1943/S2}
- **GIVEN** two changes whose checks always answer `** (Mix) the dependencies do not match mix.lock` followed by their own worktree's path
- **WHEN** each loop runs its task
- **THEN** each run parks with kind `harness`, an ask that names the harness fault and ends with `cause: deps_lock`, and two `harness_retry` events, and the inbox holds one cause `harness cause deps_lock` with both runs and one raised item counted twice

### Requirement: `coding-loop/FR-1900` - the orchestrator skill ships its lessons, a lane brief and the registers

The `lagrange-orchestrator` skill SHALL ship `references/lessons.md`,
`references/lane-brief.md` and `references/registers.md`, and its
SKILL.md SHALL name each of them, in its references list and in its
"Start of a session" steps for `lessons.md` and `registers.md`. Each
numbered lesson in `lessons.md` SHALL open with a bold rule and hold a
`Why:` line and a `How:` line. `lessons.md` SHALL end with a "Keep
learning" section that names `mix lagrange.lessons`, the bar for a new
lesson (a recurring or costly failure with evidence) and that a rule code
can enforce becomes a draft change instead. `lane-brief.md` SHALL write
its template through a quoted heredoc (`<<'EOF'`) and SHALL end the
template with the report's DONE or FAILED last line. No file of the skill
SHALL hold an IPv4 address or a path under `/home/`.

#### Scenario: the references ship and are named {#coding-loop/FR-1900/S1}
- **GIVEN** the plugin's skills directory
- **WHEN** the orchestrator skill checks run
- **THEN** the three files exist, SKILL.md names each, and its "Start of a session" section names `references/lessons.md` and `references/registers.md`

#### Scenario: every lesson has its why and how {#coding-loop/FR-1900/S2}
- **GIVEN** a copy of `lessons.md` whose lesson 3 lacks its `Why:` line
- **WHEN** the lesson shape check runs over the copy
- **THEN** it fails naming lesson 3 and `Why:`

#### Scenario: no host facts {#coding-loop/FR-1900/S3}
- **GIVEN** a copy of `lane-brief.md` with a line that holds an IPv4 address
- **WHEN** the skill checks run over the copy
- **THEN** they fail naming `lane-brief.md` and the address

### Requirement: `coding-loop/FR-1901` - the orchestrator's cycle checks delivery after a landing

The `lagrange-orchestrator` SKILL.md SHALL hold a "Delivery and effect"
section that compares each host's platform pin and deployed command with
main after a landing that changes a role, a gate or a host knob, names an
expected number with a check time, and traces upstream after three
stopgaps on one knob. The cycle's step that follows a landing SHALL name
that check, and the "Decide or ask" section SHALL say that a found defect
is fixed, not asked about.

#### Scenario: the cycle names the delivery check {#coding-loop/FR-1901/S1}
- **WHEN** the orchestrator skill checks read SKILL.md
- **THEN** a "Delivery and effect" section exists naming the pin, and the cycle step that names the proactive pass also names the delivery check

### Requirement: `coding-loop/FR-1913` - the health pass times an hourly end-to-end canary

Given the checkout and the mirror of the canary repository, the health pass (`coding-loop/FR-1616`) SHALL read the time of each stage of the newest canary round from existing records: `started`, the newest commit on the mirror's main whose subject starts `canary: start`; `picked`, the first task run of the checkout since then; `coded`, the first `turn` event since the pick; `gated`, the first green `gate_run` event routed `remote` since the turn; `landed`, the first `train_landed` event since the gate; `seen`, the first steward decision-log row of the repository since the landing. Each stage SHALL have a fixed bound counted from the stage before it (15, 45, 45, 60 and 60 minutes). The pass SHALL find one alert `canary:STAGE` for the first stage with no time whose bound has passed, and no finding for the stages after it. A round whose stages all came SHALL be found as `canary:started` only when its start is older than 2 hours; no round at all SHALL be `canary:started`. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: a round in its bounds {#coding-loop/FR-1913/S1}
- **GIVEN** stage times each inside the bound from the stage before
- **WHEN** the canary's findings are read
- **THEN** there is none, also while a missing stage is still inside its bound

#### Scenario: the first late stage names itself {#coding-loop/FR-1913/S2}
- **GIVEN** a round whose stages stop at one stage, its bound passed, and a later stage's time present
- **WHEN** the canary's findings are read
- **THEN** there is exactly one finding, `canary:STAGE` of the first missing stage, with its cause, evidence and act

#### Scenario: no new round {#coding-loop/FR-1913/S3}
- **GIVEN** no round, or a round whose stages all came 121 minutes after its start
- **WHEN** the canary's findings are read
- **THEN** the finding is `canary:started`; at 119 minutes there is none

#### Scenario: the steward sees the repository {#coding-loop/FR-1913/S4}
- **GIVEN** a decision log with rows of the canary repository before and after the landing
- **WHEN** the `seen` stage is read
- **THEN** it is the first row of the repository at or after the landing, and none when every row is earlier

### Requirement: `coding-loop/FR-1914` - the health pass checks the host SLOs

With `--slo`, the health pass SHALL read each host SLO as one number from an existing record and find `slo:NAME` when it is over its one bound: `green_to_landed`, the longest `lead_s` of the landings of the last 24 hours in the land stores of the loop checkouts (bound 7200 s); `oldest_queued`, the age of the oldest queued train entry (bound 7200 s); `check_host_idle`, how long an open `load:` hold has held turns back since the later of its start and the newest `gate_run` routed `remote` (bound 1800 s); `steward_answers:REPO`, the `ok` results of each repository the steward's decision log names in the last 24 hours, checkout rows aside (at least 1); `stuck_sessions`, the running task runs with no event for over an hour (bound 0). The free disk SLO SHALL be the disk floor of `coding-loop/FR-1659`. A number with no record SHALL give no finding. Each finding SHALL be an alert item of `coding-loop/FR-1617`.

#### Scenario: green to landed {#coding-loop/FR-1914/S1}
- **GIVEN** landed outcomes of 600 s and 9000 s leads in 24 h, one older and a failed one
- **WHEN** the SLO is read
- **THEN** it is 9000 and finds `slo:green_to_landed`; 7200 finds none

#### Scenario: the oldest train entry {#coding-loop/FR-1914/S2}
- **GIVEN** queue entries queued 100 s and 8000 s ago
- **WHEN** the SLO is read
- **THEN** it is 8000 and finds `slo:oldest_queued`; an empty queue finds none

#### Scenario: the check host idle while this host holds turns {#coding-loop/FR-1914/S3}
- **GIVEN** a load hold open for an hour and remote gates 600 s and 5000 s ago
- **WHEN** the SLO is read
- **THEN** it is 600; with no remote gate it is 3600; with no open hold there is no number; over 1800 finds `slo:check_host_idle`

#### Scenario: a repository the steward did not answer {#coding-loop/FR-1914/S4}
- **GIVEN** a decision log with an ok answer for lagrange and only a checkout row, a failure and a 25-hour-old answer for resher
- **WHEN** the SLO is read
- **THEN** lagrange counts 1, resher 0, and the one finding is `slo:steward_answers:resher`

#### Scenario: stuck sessions {#coding-loop/FR-1914/S5}
- **GIVEN** three running sessions whose newest records are 3601 s, 60 s and 7200 s old
- **WHEN** the SLO is read
- **THEN** it is 2 and finds `slo:stuck_sessions`, and every breach carries its cause, evidence and act

### Requirement: `coding-loop/FR-2163` - a runbook approves, instructs, rehearses and runs again

A runbook of `mix gatehouse.person` SHALL take `approve ARG...`, which runs `mix gatehouse.openspec.approve ARG... --commit`, and `instruct ARG...`, which runs `mix gatehouse.instruct ARG...`; both SHALL be refused for an `agent` or a `runner` before the first step. `--dry-run` SHALL run every step but `push` in a throwaway clone of the runbook's directory, uncommitted files included, and SHALL change nothing there. A step whose result the tree already holds SHALL be reported `skipped` and count as passed.

#### Scenario: approvals, a removal and a merge in one file {#coding-loop/FR-2163/S1}
- **GIVEN** a runbook with an `approve` of two changes, an `instruct` that removes a protected test and a `merge`
- **WHEN** a person runs it
- **THEN** each step exits 0 and the branch holds the three results in that order

#### Scenario: a rehearsal finds the red step {#coding-loop/FR-2163/S2}
- **GIVEN** a runbook whose third step would be refused
- **WHEN** it runs with `--dry-run`
- **THEN** it names step 3 with the refusal and the directory's files, index and refs read as before

#### Scenario: a second run goes on where the first stopped {#coding-loop/FR-2163/S3}
- **GIVEN** a runbook that stopped at its third step, whose cause is gone
- **WHEN** it runs again
- **THEN** the first two steps read `skipped`, the third runs, and no commit is made twice

#### Scenario: an agent cannot run them {#coding-loop/FR-2163/S4}
- **GIVEN** a runbook with a `check` before an `approve`
- **WHEN** an `agent` runs it
- **THEN** it is refused, names the step, and the `check` did not run

### Requirement: `coding-loop/FR-1962` - a crash-looping loop unit is an alert, and the watch builds before it reads

The health pass SHALL raise one alert `restarts:ACCOUNT:UNIT` for a `lagrange-loop-*` unit of a loop account that restarted more than `restarts_15min` (default 3) times in the last 15 min, naming the count and the unit's last error line, and SHALL resolve it once the count is at or under the bound. Before each tick the watch SHALL run `mix compile` in its checkout, once per tree of `HEAD`; when the build fails it SHALL keep one `build` alert naming the tree, the exit status and the last error line, and SHALL hold its ticks without exiting until the tree moves. Only a build that exits 1 with a compiler error in its output (`== Compilation error`, `(CompileError)`, an `error:` line of the compiler) and no transport or seat failure of the remote build (`lacks these prerequisite commits`, `does not hold`, `waits for a seat`, an ssh failure) SHALL hold until the tree moves; any other failed build did not finish (exit 124 past a seat's wall time, 75 with no free seat, a transport failure, an exit with no compiler error) and SHALL hold only its own tick, the next tick building the same tree again under the same alert. Every held tick SHALL log one line naming the hold and when the watch builds again.

#### Scenario: a unit past 3 restarts is named with its last error {#coding-loop/FR-1962/S1}
- **GIVEN** the collector's `restarts-dev1.txt` lists `lagrange-loop-resher.service` with 4 restarts and an `UndefinedFunctionError` line, and `lagrange-loop-lagrange.service` with 3
- **WHEN** the health pass runs
- **THEN** one alert `restarts:dev1:lagrange-loop-resher.service` names 4 restarts and the error line; with the file empty it is gone

#### Scenario: a red build holds the watch until the tree moves {#coding-loop/FR-1962/S2}
- **GIVEN** a checkout whose build exits 1 with `** (CompileError) lib/a.ex:1: undefined function x/0`
- **WHEN** the watch ticks twice, then the tree moves and builds green
- **THEN** it builds once, holds both ticks and keeps one `build` alert naming the error line; on the new tree it builds once more, ticks and closes the alert; a green tree builds once however often it ticks

#### Scenario: a build that did not finish is retried at the next tick {#coding-loop/FR-1962/S3}
- **GIVEN** a checkout whose build exits 124 with `lane-gate: seat 2 of resher ran over its wall time of 3600 s; stopped` (or 75, or any exit whose output carries no compile error)
- **WHEN** the watch ticks twice on the same tree
- **THEN** each tick builds again, holds only that tick, and keeps one `build` alert naming the line; the first green build ticks and closes the alert

### Requirement: `coding-loop/FR-2059` - a loop start applies its pending loop migrations

When `mix lagrange.loop watch` or a `mix lagrange.loop run` other than `--dry-run` starts on a loop database that lacks loop migrations (`coding-loop/FR-512`), it SHALL apply them through the migration path `setup` uses, in the same order, log the first missing migration, and go on. When applying fails it SHALL refuse, naming the missing migration, the failure and `run mix lagrange.loop setup`. The start SHALL not prepare the database server or write the OS service unit; those stay with `setup`. Every other command keeps the refusal of `coding-loop/FR-512`.

#### Scenario: a watch start on a database one migration behind migrates and ticks {#coding-loop/FR-2059/S1}
- **GIVEN** a loop database without the migration `20261205145236_keep_an_inbox_cursor_per_client` and without its table
- **WHEN** `mix lagrange.loop watch --once` starts
- **THEN** it logs the missing migration, the migration is applied, the watch ticks, and no setup line (`the loop's database is ready`, the unit) is printed

#### Scenario: a migration that fails to apply refuses the start naming it {#coding-loop/FR-2059/S2}
- **GIVEN** a loop database without the record of `20261205145236_keep_an_inbox_cursor_per_client` whose `inbox_cursors` table already exists
- **WHEN** `mix lagrange.loop watch --once` starts
- **THEN** it exits with an error naming the migration, the failure about `inbox_cursors` and `run mix lagrange.loop setup`, and the migration stays unrecorded

### Requirement: `coding-loop/FR-1963` - the watch stops a run unit its loop no longer needs

At each tick in the unit start mode the watch SHALL read the active `lagrange-loop-<id>` units against their loops. A unit whose loop ended in the database SHALL be stopped once its loop recorded nothing for `stale_after` seconds. A unit whose loop is live, recorded nothing for `limit_wait` seconds, whose control group holds no process but the VM's, and whose turn waits neither on the usage limit nor on the load hold, SHALL be stopped and its loop SHALL end failed with an `orphaned` event, so its locks and slot free. Each stop SHALL be recorded as a `unit_stopped` event naming the reason.

#### Scenario: an ended loop's unit is stopped {#coding-loop/FR-1963/S1}
- **GIVEN** an active unit `lagrange-loop-<id>` whose loop ended failed
- **WHEN** the watch ticks
- **THEN** it stops the unit and records `unit_stopped` with `its loop already ended failed`

#### Scenario: a silent live loop with no agent ends as an orphan {#coding-loop/FR-1963/S2}
- **GIVEN** a live loop silent past `limit_wait` whose unit holds only the VM, and another whose unit also holds an agent process
- **WHEN** the watch ticks
- **THEN** the first unit is stopped and its loop ends failed with an `orphaned` event; the second is left alone

### Requirement: `coding-loop/FR-1945` - a change whose newest loop ended with open tasks starts again

A change with open tasks whose newest code loop ended `converged` or `waiting`, and that no other wait of the tick names, SHALL get a wait line and SHALL start again: while one of its runs waits on an ask, the line SHALL name that run and its ask; while a code loop of it started at the base commit, the line SHALL say it starts again on the next one; otherwise the watch SHALL start it from its newest loop's branch.

#### Scenario: a converged change starts on the next base commit {#coding-loop/FR-1945/S1}
- **GIVEN** an approved change with open tasks whose newest loop converged at the base commit, and a change that depends on it
- **WHEN** the watch ticks, then the base moves and it ticks again
- **THEN** the first tick names it as starting again on the next base commit, in its dependant's line too; the second starts it from its loop's branch

#### Scenario: a waiting run's ask is named {#coding-loop/FR-1945/S2}
- **GIVEN** a change whose newest loop waits with one run asking `which currency does it post?`
- **WHEN** the base moves and the watch ticks
- **THEN** the change does not start and its line names the run and its ask

### Requirement: `coding-loop/FR-1946` - asks that no answer is needed for leave the inbox

At each tick a waiting run whose change has a code loop newer than the run's own SHALL be withdrawn with the reason `its loop was superseded by loop <id>`. A run parked by a harness fault SHALL be retried without an answer, as a moved base retries it (`coding-loop/FR-795`), once the host's load is under its cores and its disk is over the floor (`coding-loop/FR-691`).

#### Scenario: a superseded run's ask is withdrawn {#coding-loop/FR-1946/S1}
- **GIVEN** a run waiting in loop L1 of a change whose newer loop L2 failed
- **WHEN** the watch ticks
- **THEN** the run is withdrawn naming L2 and no run of the change waits

#### Scenario: a harness park is retried once the load falls {#coding-loop/FR-1946/S2}
- **GIVEN** a harness park on an unmoved base
- **WHEN** the watch ticks at a load over the host's cores, then under them
- **THEN** the first tick keeps the park; the second withdraws it and starts the change

### Requirement: `coding-loop/FR-1947` - an idle check host while work waits is an alert

The health pass SHALL raise `idle:HOST` for each check host while, for `idle_minutes` (default 15) of passes in a row, every check host's one-minute load is under a quarter of its CPUs, the loops run fewer than `idle_agents` (default 3) agent sessions, no usage refusal was placed in the last 15 min, and work waits: live loops on a turn hold, changes a watch may start (each watch records them with its tick), open asks or queued lanes. The alert SHALL name the load, the agents, the work and its top cause, a turn hold first, and SHALL resolve at the first pass that is not idle.

#### Scenario: an idle check host with waiting changes is named {#coding-loop/FR-1947/S1}
- **GIVEN** a check host at load 3.5 of 64, one agent session, and a watch that records 5 changes it may start, waiting on a claim
- **WHEN** the pass runs every 5 min for 15 min
- **THEN** the passes before 15 min raise nothing and the one at 15 min raises `idle:HOST` naming the 5 changes and the claim as the top cause

#### Scenario: a busy host, three agents or no work raise nothing {#coding-loop/FR-1947/S2}
- **GIVEN** the same watch, then a check host at load 20 of 64, then 3 agent sessions, then no waiting work
- **WHEN** the pass runs every 5 min for 15 min in each case
- **THEN** no `idle:` alert is raised

### Requirement: `coding-loop/FR-2105` - a run that waits with no recorded ask can still be answered

A waiting run whose ask is missing, empty or only whitespace SHALL be answerable as any other (`coding-loop/FR-206`): the answer SHALL be recorded and the run SHALL resume. Every place that shows or stores the ask SHALL read it trimmed, and a blank one as `the run waits with no recorded ask`, never as an empty text.

#### Scenario: a blank ask is answered and named {#coding-loop/FR-2105/S1}
- **GIVEN** a run that waits with an ask that is blank or only whitespace
- **WHEN** a client answers it
- **THEN** the answer is recorded and the run resumes; the inbox and the watch name it `the run waits with no recorded ask` instead of an empty text

### Requirement: `coding-loop/FR-10157` - a returned landing's change starts before new work

`Lagrange.Loop.Train.returned/1` SHALL give the changes whose newest handed event (`land_queued`, `land_returned`, `land_red`, `landed`) is `land_returned`. The watch SHALL order those changes before every other startable change, and order each group by `coding-loop/FR-492`, so a free slot resumes a returned run before it starts new work. A returned change SHALL still wait on a conflicting lock, the seat's target and the machine's limit.

#### Scenario: a returned change takes the free slot {#coding-loop/FR-10157/S1}
- **GIVEN** startable changes a, b and zz, a seat target of one free slot, and zz returned
- **WHEN** the watch decides
- **THEN** it starts zz; with nothing returned it starts a

#### Scenario: the newest handed event decides {#coding-loop/FR-10157/S2}
- **GIVEN** zz queued then returned, y returned then queued again, and x landed
- **WHEN** the returned changes are read
- **THEN** they are only zz

### Requirement: `coding-loop/FR-10156` - the seat items name the lock holder most changes wait on

`Lagrange.Loop.Seat.holder/1` SHALL pick, from the watch's waiting lines whose cause is `claim` (`coding-loop/FR-10155`), the holder whose locks the most changes wait on, naming it by its change when the line names one, the first by name on a tie, and nil when no line waits on a lock. The seat-idle item (`coding-loop/FR-564`) and the seat-busy item (`coding-loop/FR-2132`) SHALL append "N changes wait on locks held by H" and up to three of those locks to their reason, and SHALL carry the holder in their data.

#### Scenario: the holder most changes wait on {#coding-loop/FR-10156/S1}
- **GIVEN** waiting lines of 25-a on the migration lock and of 26-b on the path lock of `docs/roadmap.md`, both "held by loop:/home/gate/loops/resher for change 24-x", 27-c on a shape lock held by d's loop, and 28-e waiting on 24-x
- **WHEN** the holder is picked
- **THEN** it is 24-x with 2 changes and those two locks, and a line that only waits on a change names no holder

#### Scenario: the seat-idle item names the holder {#coding-loop/FR-10156/S2}
- **GIVEN** a seat 3 below its target for 35 minutes with those waiting lines
- **WHEN** the seat-idle item opens
- **THEN** its reason holds "2 changes wait on locks held by 24-x: the migration lock" and its data holds the holder 24-x with 2 changes

### Requirement: `coding-loop/FR-2241` - a slot's git deps meet its mix.lock before a turn

After the runner checks a run's branch out in its worktree, and before the
run's first turn or an answer's turn, it SHALL compare the `HEAD` of each git
dependency checked out under `deps/<name>` with the commit the worktree's
`mix.lock` names. On a mismatch it SHALL bring that checkout to the locked
commit from a local source first: the repository root's `deps/<name>`, another
slot's of the same pool, or a warm seed's (`coding-loop/FR-446`) that holds
the commit, by a `git fetch` from it and a detached checkout. When no local
source holds it, the runner itself SHALL run its refetch (`mix deps.get`). It
SHALL record one `slot_deps_synced` event naming each dependency moved, its
old and new commit and its source. A mismatch left after the refetch SHALL
hold the run before any turn with no ask, as `coding-loop/FR-10018` states,
its `verdict` event naming each dependency and both commits; it SHALL NOT
reach an agent's turn. A dependency `deps/` lacks
is left to the preparation (`coding-loop/FR-447`, `coding-loop/FR-448`).

#### Scenario: a stale dependency is taken from a local source {#coding-loop/FR-2241/S1}
- **GIVEN** a worktree whose `mix.lock` pins `dep` at commit N, whose `deps/dep` holds commit O after the first task's turn, and a repository root whose `deps/dep` holds N
- **WHEN** the runner starts the next task
- **THEN** `deps/dep` holds N before the turn, the refetch did not run, and one `slot_deps_synced` event names `dep`, O, N and the root's `deps/dep`

#### Scenario: a commit no local source holds goes to the runner's refetch {#coding-loop/FR-2241/S2}
- **GIVEN** a slot whose `deps/dep` holds O against a lock at N, and a local source that holds only O
- **WHEN** the slot's deps are brought to the lock
- **THEN** the refetch runs once, `deps/dep` holds N, the move names `deps.get` as its source, and a second pass fetches nothing

#### Scenario: a mismatch the refetch cannot mend holds the run with no ask {#coding-loop/FR-2241/S3}
- **GIVEN** a worktree whose `deps/dep` holds O against a lock at N, no local source holding N, and a refetch that fails
- **WHEN** the runner starts the next task
- **THEN** the task's run is `waiting` with no ask on the hold `env:slot-deps` of `coding-loop/FR-10018`, its `verdict` event names `dep`, O and N, and the coder got no turn for that task

### Requirement: `coding-loop/FR-155` - one lander per repository lands queued branches in order

`mix gatehouse.land enqueue BRANCH [--change CHANGE]`, or `mix
gatehouse.land enqueue` inside a lane, SHALL add an entry naming the
branch, its change, its head sha, the lane's path and the time to a queue
under the repository's common git directory (`git rev-parse
--git-common-dir`), so that every worktree of the repository reads one
queue; a branch already queued SHALL keep its place and get its head
updated. `mix gatehouse.land run` SHALL take the lander lock, a file in
the same place holding the lander's pid and process start time, created
only when absent; a lock whose pid is not alive or whose start time
differs SHALL be removed and taken. When a live lander holds the lock,
`run` SHALL print its pid and the queue's length and exit 0 at once. The
lander SHALL land the entries first in, first out, one at a time, by the
steps of `coding-loop/FR-032` and `lagrange-reviewer/references/landing.md`,
taking a heavy-run seat (`testing/FR-935`) for a finish gate that runs on
this machine, until no entry is left to land, and then release the lock.
An entry that lands SHALL leave the queue with its merge sha in the land
log; an entry whose step fails SHALL be logged with the step and its
finding and handled by `coding-loop/FR-10394`. `mix gatehouse.land status` SHALL print the
lander, the queue in order and the last ten outcomes. The loop runner
SHALL land through the same queue.

#### Scenario: two orchestrators, one lander {#coding-loop/FR-155/S1}
- **GIVEN** a fixture repository with two lane worktrees, each green alone, and branches A and B enqueued in that order from different worktrees
- **WHEN** `mix gatehouse.land run` starts in one worktree and, while it lands A, `mix gatehouse.land run` starts in the other
- **THEN** the second exits 0 at once naming the first's pid, the base gains the merge of A and then the merge of B, and the queue is empty

#### Scenario: a dead lander's lock {#coding-loop/FR-155/S2}
- **GIVEN** a lock naming a pid that is not alive, and one queued entry
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it takes the lock, lands the entry and removes the lock

#### Scenario: a reused pid {#coding-loop/FR-155/S3}
- **GIVEN** a lock naming the pid of a live process whose start time differs from the lock's
- **WHEN** `mix gatehouse.land run` runs
- **THEN** it treats the lock as stale and lands

#### Scenario: enqueue twice {#coding-loop/FR-155/S5}
- **GIVEN** A and B queued, and A's lane commits once more
- **WHEN** `mix gatehouse.land enqueue` runs in A's lane
- **THEN** the queue holds A then B, and A's entry names the new head

#### Scenario: the runner uses it {#coding-loop/FR-155/S6}
- **GIVEN** the loop runner with a finished change and a lane entry queued before it
- **WHEN** the runner lands the change
- **THEN** the change's branch is enqueued after the lane's entry and lands after it

### Requirement: `coding-loop/FR-12435` - a loop base that diverged heals, or one item says what stops it

Every commit a landing makes for derived or formatted files SHALL carry a `Loop-Run:` trailer. The heal of `coding-loop/FR-881` SHALL count a local-only commit of the runner's identity with that trailer as the runner's, with or without a `Change:` trailer. At most one open item SHALL name a diverged base: `diverged:BASE` or `heal_unpushed:BASE`, else `unfollowed:BASE` where the base has no upstream set, and it SHALL close when the base no longer diverges.

#### Scenario: a landing's own commit heals {#coding-loop/FR-12435/S1}
- **GIVEN** a local `main` ahead of a moved mirror by a task commit and a regenerated snapshot, both with `Loop-Run:`
- **WHEN** the watch ticks with `push: true`
- **THEN** local `main` equals the mirror's, both commits are queued to land, and no item is open

#### Scenario: one item for a base the heal keeps {#coding-loop/FR-12435/S2}
- **GIVEN** a local `main` ahead of a moved mirror by a person's commit
- **WHEN** the watch ticks twice, and again after the mirror's `main` was merged
- **THEN** the one item is `diverged:main`, and it is closed after the merge

#### Scenario: a base with no upstream set {#coding-loop/FR-12435/S3}
- **GIVEN** the base of S2 with no upstream set
- **WHEN** the watch ticks, the base gains a commit, and the watch ticks again
- **THEN** the one item is `unfollowed:main`, names the current commit, and closes after the merge

### Requirement: `coding-loop/FR-12434` - a run whose session still writes is not silent

The watch SHALL open no `silent` item (`coding-loop/FR-886`) for a live loop while a session record of the loop's directory, a subagent's included, in the loop's session store was written within `silent_after` seconds.

#### Scenario: a long turn that writes {#coding-loop/FR-12434/S1}
- **GIVEN** a live loop whose last event is 62 min old and whose session or subagent wrote 4 min ago
- **WHEN** the watch ticks
- **THEN** no `silent` item is open

#### Scenario: a session that stopped writing {#coding-loop/FR-12434/S2}
- **GIVEN** a live loop whose last event and session record are both older than `silent_after`
- **WHEN** the watch ticks
- **THEN** its `silent` item is open

### Requirement: `coding-loop/FR-1956` - an invariant checker runs outside the loop and is watched

The loop host SHALL evaluate the invariant set of `Lagrange.Loop.Invariants` every health period from the root collector's files and the health pass, and neither SHALL load a product checkout's `_build`. The collector SHALL write a heartbeat each period, and the check host SHALL raise a person alert when that heartbeat is older than 10 minutes. An alert item that the orchestrator inbox has not read for 30 minutes SHALL also be written to the person channel the host profile names.

#### Scenario: an unread alert reaches the person channel {#coding-loop/FR-1956/S1}
- **GIVEN** an open alert item raised 31 minutes ago that no inbox read has returned, and a fake person channel
- **WHEN** the health pass runs
- **THEN** the person channel holds one message naming the alert, and a second pass writes no second message for it

#### Scenario: a stale heartbeat is a person alert {#coding-loop/FR-1956/S2}
- **GIVEN** a heartbeat file written 11 minutes ago and a fake clock
- **WHEN** the heartbeat check runs
- **THEN** it returns one person alert naming the host and the heartbeat's age

### Requirement: `coding-loop/FR-1957` - every active unit makes progress and every held resource has a lease

A loop, run or answer unit SHALL be an alert when its restart count rose by 3 or more in 15 minutes or when it wrote no progress line for 30 minutes. The checker SHALL heal it at most twice per incident by stopping it, rebuilding the app's build when the last failure names a module that is not available, and starting it. The transient unit of one run or answer (`lagrange-loop-<run8>`, `lagrange-loop-run-<id>`, `lagrange-run-*`, `lagrange-answer-*`) holds an open task: the checker SHALL NOT stop it, SHALL NOT count its silence as stuck, since an agent turn writes no journal line for as long as it runs, and SHALL raise a rising restart count as an alert with no heal; the watch ends such a unit once it is dead or silent with no agent process (`coding-loop/FR-1963`). Every lock, claim and check-host seat SHALL carry a lease that progress renews, and a lease 30 minutes past its renewal SHALL be released with the holder's run parked as `harness`.

#### Scenario: a crash loop the failed list cannot see is healed twice, then escalated {#coding-loop/FR-1957/S1}
- **GIVEN** collector files that show a unit `active` with NRestarts 12 now and 3 fifteen minutes ago, a last failure "module Resher.Extensions.Expr.CustomEq is not available", and a fake systemctl and build runner
- **WHEN** the checker runs three times as the count keeps rising
- **THEN** the first two runs stop, rebuild and start the unit once each, and the third raises a person alert and runs no heal

#### Scenario: a run's unit is never stopped, a watch's unit still heals {#coding-loop/FR-1957/S3}
- **GIVEN** collector files with a run unit `lagrange-loop-0652844d.service` silent for 38 minutes, an answer unit silent for 160 minutes, a run unit whose restarts rose by 4, and the watch unit `lagrange-loop-resher.service` silent for 31 minutes
- **WHEN** the checker runs
- **THEN** no run or answer unit is stopped and the silent ones raise nothing, the rising run unit raises an alert with no heal, and the watch unit is stopped and started

#### Scenario: a lock held by a run with no progress is released {#coding-loop/FR-1957/S2}
- **GIVEN** the migration lock held by a run whose newest event is 31 minutes old
- **WHEN** the checker runs
- **THEN** the lock is free, the run is `waiting` with kind `harness`, and one `lease:expired` event names both

### Requirement: `coding-loop/FR-1958` - every hold has an owner and a deadline

Every hold SHALL record who placed it, a time until which it holds, and the name of its lift check. The checker SHALL lift a machine hold whose check passes and SHALL raise `hold:overdue` to the holder of a hold past its time. The `park_ceiling` ratio SHALL open one fix item per stream and SHALL NOT place a hold.

#### Scenario: an environment-caused hold lifts when the environment is well {#coding-loop/FR-1958/S1}
- **GIVEN** a machine hold with the check `disk_floor` and a fake disk check that now passes
- **WHEN** the checker runs
- **THEN** the hold is lifted with a `lifted` event naming the check

#### Scenario: a person hold past its deadline asks its owner {#coding-loop/FR-1958/S2}
- **GIVEN** a staging pause by `orchestrator` whose time passed 1 minute ago
- **WHEN** the checker runs
- **THEN** one `hold:overdue` item for `orchestrator` names the hold and it is not lifted

#### Scenario: the park ratio opens a fix item, not a hold {#coding-loop/FR-1958/S3}
- **GIVEN** a stream whose last 10 tasks hold 4 parks with a park_ceiling of 0.3
- **WHEN** the stream cost is judged
- **THEN** no `stream:` hold exists and one fix item names the stream and its ratio

### Requirement: `coding-loop/FR-1959` - main is green on the full suite within 60 minutes of a landing

When the green ref of a repository is not its main tip and no full prove of the tip younger than 60 minutes runs, the checker SHALL raise `main:unproven`; when the prove of the tip is red it SHALL raise `main:red`, stop landings on that repository and open one fix item for the landing's owner.

#### Scenario: an unproven main past its bound is an alert {#coding-loop/FR-1959/S1}
- **GIVEN** a main tip landed 61 minutes ago, a green ref on its parent and no prove running
- **WHEN** the checker runs
- **THEN** one `main:unproven` alert names the repository and the tip

#### Scenario: a red main stops landings {#coding-loop/FR-1959/S2}
- **GIVEN** a red full prove of the main tip
- **WHEN** the checker runs
- **THEN** the repository's landing hold exists with its owner and time, and one fix item names the tip and the failed step

### Requirement: `coding-loop/FR-1960` - capacity, delivery, disk, asks and sessions stay within their bounds

The checker SHALL raise an alert and run its heal when:

- runnable approved work waits for 15 minutes while two or more check-host seats or any loop slot are free;
- a build or test runs on the agents host;
- a deployed pin differs from main 2 hours after a landing;
- free disk on a loop or check host is under 12 %;
- an ask is older than 4 hours, or its run ended over 1 hour ago;
- a recorded session stopped by a limit, a sign-in or a crash has not resumed 10 minutes after its reset, or 10 minutes after another account had room.

#### Scenario: free seats with runnable work start it {#coding-loop/FR-1960/S1}
- **GIVEN** one runnable approved change, 3 free check-host seats for 16 minutes and a fake starter
- **WHEN** the checker runs
- **THEN** the starter is called once for the change and one `idle:178` event is recorded

#### Scenario: an ask whose run ended is closed {#coding-loop/FR-1960/S2}
- **GIVEN** an ask item whose loop ended `stopped` 61 minutes ago
- **WHEN** the checker runs
- **THEN** the item is closed with a notice that names the ended loop

#### Scenario: a stopped lane session past its bound is an alert {#coding-loop/FR-1960/S3}
- **GIVEN** a recorded lane session whose log ended on a limit line with a reset 11 minutes ago and no resume marker
- **WHEN** the checker runs
- **THEN** one `session:stopped` alert names the session and its account

### Requirement: `coding-loop/FR-1961` - fault drills prove the heals, and the weekly vitals state the lane-retirement condition

`mix lagrange.loop drill FAULT --copy DIR` SHALL refuse unless the copy's profile names its own user and a database other than the live loops'. It SHALL inject the named fault, and SHALL record the injection, detection and heal times against the fault's bound. `mix lagrange.loop vitals --week` SHALL print:

- the 178 idle share, the 130 overload share and the loop idle share;
- MTTD, MTTR and the share of incidents healed without a person;
- tasks closed per day and hand acts;
- each clause of the lane-retirement condition with its measured value.

#### Scenario: a drill against a live loop is refused {#coding-loop/FR-1961/S1}
- **GIVEN** a copy profile whose database is the live Lagrange loop's
- **WHEN** `drill build_deleted` runs
- **THEN** it exits non-zero naming the database and injects nothing

#### Scenario: a drill past its bound is red {#coding-loop/FR-1961/S2}
- **GIVEN** a fake copy where the fault `build_deleted` is detected after 7 minutes against a bound of 5
- **WHEN** the drill records its times
- **THEN** its verdict is red and names the bound and the measured minutes

#### Scenario: the vitals print each retirement clause {#coding-loop/FR-1961/S3}
- **GIVEN** a week of fake events with one bridge run and 95 % of incidents healed without a person
- **WHEN** `vitals --week` runs
- **THEN** the output names the clause "no bridge script ran" as not met with the count 1, and the clause "90 % healed without a person" as met with 95 %

### Requirement: `coding-loop/FR-1944` - only a coder's park counts toward a stream's park share

The stream breaker (`coding-loop/FR-031`) SHALL count in its window only converged tasks and the parks a coder caused. A harness fault, and a verdict whose run kind is other than `agent`, whose data names `environment`, `blocked_kind` or `hold`, whose verdict is `held`, or whose ask is the runner's `the base ...` or `the machine ...` ask, SHALL leave the window and its size.

#### Scenario: machine parks never count {#coding-loop/FR-1944/S1}
- **GIVEN** a stream with 6 converged tasks, a harness fault and six machine or wait parks
- **WHEN** the watch ticks
- **THEN** the stream is not held, no fix item is opened, and its change starts

#### Scenario: four coder parks of ten open a fix item {#coding-loop/FR-1944/S2}
- **GIVEN** a stream with 6 converged tasks, a harness fault and 4 coder parks
- **WHEN** the watch ticks
- **THEN** the stream is not held, its change starts, and one fix item `stream:park:<name>` names 0.4 of its last 10 tasks

### Requirement: `coding-loop/FR-805` - the base is merged by the mirror ref the loop tracks

When the loop brings the base into a run branch, at a task start and on an answer, it SHALL resolve the base name to a ref in this order: `origin/NAME`, `server/NAME`, then the local branch NAME, taking the first that names a commit after the fetch. It SHALL fetch, test ancestry, merge and record the `base_merged` event by that ref. A checkout with no local branch NAME SHALL merge the mirror ref exactly as a checkout that has one.

#### Scenario: a checkout with only the mirror ref gets the base {#coding-loop/FR-805/S1}
- **GIVEN** a checkout with `origin/main` two commits ahead of a run branch and no local `main`
- **WHEN** an answer asks to bring main into the branch
- **THEN** the branch holds `origin/main`, and `base_merged` records base `origin/main` and its commit

#### Scenario: a local branch still works {#coding-loop/FR-805/S2}
- **GIVEN** a checkout with a local `main` and no remote named `origin` or `server`
- **WHEN** the base is brought in
- **THEN** the local `main` is merged as before

### Requirement: `coding-loop/FR-806` - a base that cannot be resolved is reported

When no candidate ref of `coding-loop/FR-805` names a commit, the loop SHALL NOT start the task or resume the coder. It SHALL record `base_unresolved` with the base and the refs tried, and park the run with the ask `the base BASE cannot be resolved (tried REFS)`.

#### Scenario: no ref resolves {#coding-loop/FR-806/S1}
- **GIVEN** a checkout with no `origin/main`, no `server/main` and no local `main`
- **WHEN** a task starts
- **THEN** the run is parked with the ask naming `main` and the three refs, one `base_unresolved` event is recorded, and the coder is not started

#### Scenario: an answer does not go on {#coding-loop/FR-806/S2}
- **GIVEN** the same checkout and a decided answer "bring main into the branch"
- **WHEN** the answer is delivered
- **THEN** the run parks again with the same ask and no coder turn is spent

### Requirement: `coding-loop/FR-2233` - a withdraw builds the roadmap at most once

The withdraw of `coding-loop/FR-248` SHALL read every waiting run's task against one roadmap of the tree: the watch tick's when the tick gives it, else one built for the whole withdraw. It SHALL NOT build a roadmap for each waiting run.

#### Scenario: the withdraw reads the roadmap it is given {#coding-loop/FR-2233/S1}
- **GIVEN** change `c` with tasks 1.1 and 1.2, each with a waiting run, and no dependency in the tree
- **WHEN** the withdraw runs alone, then with a roadmap whose row for `c` holds 1.1 on `x`, which has not landed
- **THEN** the first withdraws nothing, and the second withdraws 1.1 alone with `withdrawn: held by its dependency x, which has not landed`

### Requirement: `coding-loop/FR-2234` - a wait line spells each change's own wait once

The waiting line of `coding-loop/FR-271` SHALL spell the chain of a change it waits on at that change's first mention in the line. A later mention in the same line SHALL name the change, with what the dependent cites of it, and SHALL NOT spell its chain again. A dependency that is a draft, whose loop ended, or whose run waits or holds SHALL keep that one clause at every mention.

#### Scenario: a lattice of shared dependencies {#coding-loop/FR-2234/S1}
- **GIVEN** draft `a`, approved `x1` and `y1` depending on `a`, approved `xN` and `yN` depending on `x(N-1)` and `y(N-1)` up to 8, and approved `z` depending on `x8` and `y8`
- **WHEN** the watch ticks
- **THEN** `z`'s line holds `xN, which waits on` and `yN, which waits on` once each, names `a, a draft`, and is under 2,000 bytes

### Requirement: `coding-loop/FR-2235` - a held run names its hold

When a blocked note holds a change's waiting run (`coding-loop/FR-779`) and its newest loop ended with open tasks (`coding-loop/FR-1945`), the watch SHALL give the change the line `its run R holds on HOLD, which lifts by itself`. Each dependent's chain SHALL read `whose run R holds on HOLD`, with no ask. When a run of the change waits on an ask, the line SHALL name that ask. A waiting run with no ask and no hold SHALL keep the line of `coding-loop/FR-2105`.

#### Scenario: a held run's change and its dependent {#coding-loop/FR-2235/S1}
- **GIVEN** approved `c` whose newest loop ended waiting, with run R of task 1.1 held on `change:x`, and approved `d` depending on `c`
- **WHEN** the watch ticks after main moved
- **THEN** `c` waits with `its run R holds on change:x, which lifts by itself`, and `d`'s line names `c, whose run R holds on change:x` and no ask

### Requirement: `coding-loop/FR-934` - each change gets a forecast start and end from capacity and delivery rate

The loop SHALL forecast, per repository, the approved and in-progress
changes by list scheduling over days. It SHALL place in-progress changes
first, then take changes in the watch's start order and start each on the
first day that every dependency has ended and its stream has a free slot.
A stream's slots SHALL be its configured `forecast: [wip:]`, else its
measured concurrency (`verification/FR-1419`), at least 1, and the slots
of all streams SHALL NOT exceed the repository's turn limit. A started
change SHALL last its open tasks divided by its stream's median weekly
rate per slot; its late end SHALL come from the same placement with the
20th-percentile rate. A `thin` stream SHALL use the repository's rate.
Each change SHALL get its start, end, late end, dependency rung and rank.
Each stream, the repository and each `milestone:` SHALL get the end and
late end of their last change, and the chain that sets the repository's
end SHALL be marked critical.

#### Scenario: a stream runs no more than its slots {#coding-loop/FR-934/S1}
- **GIVEN** stream `gates` with 2 slots and a median rate of 28 tasks a week, and approved changes `a` (8 open tasks), `b` (4) and `c` (4) with no dependencies in that start order
- **WHEN** the forecast runs on day 0
- **THEN** `a` runs day 0 to day 4, `b` day 0 to day 2, and `c` starts on day 2 and ends on day 4

#### Scenario: dependencies come first {#coding-loop/FR-934/S2}
- **GIVEN** the changes of S1 and change `d` (2 open tasks) first in start order, depending on `a`
- **WHEN** the forecast runs
- **THEN** `d` starts on day 4, when `a` ends, though a slot is free earlier, and `d` is on rung 1

#### Scenario: the late end uses the low rate {#coding-loop/FR-934/S3}
- **GIVEN** the changes of S1 and a 20th-percentile rate of 14 tasks a week
- **WHEN** the forecast runs
- **THEN** `a` has a late end on day 8 and the stream `gates` a late end on day 8

#### Scenario: the critical chain and a milestone {#coding-loop/FR-934/S4}
- **GIVEN** the changes of S2, with `d` carrying `milestone: m1`
- **WHEN** the forecast runs
- **THEN** `a` and `d` are marked critical and milestone `m1` ends on day 5

### Requirement: `coding-loop/FR-935` - a change the forecast cannot place is named with its reason, never placed at now

The forecast SHALL leave unplaced, with a reason, a draft change
(`draft`), a change in a dependency cycle (`cycle`), a change naming a
dependency that is no change and no archived change (`unknown_dependency`,
with the name), a change with no tasks (`no_tasks`), a change whose stream
and repository counted no landed task in the window (`no_rate`), and a
change depending on an unplaced one (`after_unplaced`). A change under a
change, stream or limit hold SHALL be placed and marked `held` with the
hold's target; an `all` hold SHALL mark the whole forecast `held` with its
since time.

#### Scenario: an unknown dependency is named {#coding-loop/FR-935/S1}
- **GIVEN** approved change `e` depending on `151`, which names no change
- **WHEN** the forecast runs
- **THEN** `e` has no start, its reason is `unknown_dependency 151`, and a change depending on `e` reads `after_unplaced`

#### Scenario: no rate leaves the change unplaced {#coding-loop/FR-935/S2}
- **GIVEN** a repository with no landed task in the window and an approved change with 5 open tasks
- **WHEN** the forecast runs
- **THEN** the change reads `no_rate` and has no start and no end

#### Scenario: a held change is still planned {#coding-loop/FR-935/S3}
- **GIVEN** change `a` of S1 under hold `change:a` and an `all` hold since 2026-11-25T13:00Z
- **WHEN** the forecast runs
- **THEN** `a` keeps its start and end, is marked held by `change:a`, and the forecast is marked held since 2026-11-25T13:00Z

### Requirement: `coding-loop/FR-936` - the reporter sends the forecast and the command prints it

The state reporter SHALL add `priority`, `stream`, `milestone` and a
`forecast` map (start, end, late end, rung, rank, critical, held, reason)
to each `openspec.change` value, and SHALL report one
`forecast.repo/REPO` subject with the computed time, the base commit, the
window, each stream's rates, slots, open tasks, end and late end, the
repository's end and late end, each milestone's end and late end, the
critical chain, and the count of unplaced changes per reason. It SHALL
recompute the forecast when the base commit changes or the last one is an
hour old, keep it in `.git/gatehouse/forecast.json`, and on a failed
computation keep reporting the last one with its time.
`mix lagrange.loop forecast [--json]` SHALL print the same forecast and
change no state.

#### Scenario: the change value carries its forecast {#coding-loop/FR-936/S1}
- **GIVEN** a loop checkout with the changes of S1 and a forecast file
- **WHEN** the reporter writes its state
- **THEN** `openspec.change/lagrange/c` carries stream `gates`, its priority and a forecast with start on day 2, end on day 4 and rung 0, and `forecast.repo/lagrange` names the base commit and the stream end

#### Scenario: no recomputation within the hour {#coding-loop/FR-936/S2}
- **GIVEN** a forecast computed 20 minutes ago on the current base commit
- **WHEN** the reporter runs
- **THEN** it reports from the file without computing; after the base commit changes it computes again

#### Scenario: the command prints without writing {#coding-loop/FR-936/S3}
- **GIVEN** a loop checkout with a forecast file
- **WHEN** `mix lagrange.loop forecast --json` runs
- **THEN** it prints the forecast and the checkout's files and loop store are unchanged

### Requirement: `coding-loop/FR-2237` - an answer re-homes a waiting run whose slot root is another host's

When an answer is delivered to a waiting run (`coding-loop/FR-005`,
`coding-loop/FR-462`) whose loop's recorded worktree does not exist on this
host and does not lie in this host's slot pool directory, the answer SHALL
NOT add a worktree at the recorded path (`coding-loop/FR-375`). When the run's
kept work is in this repository (its kept ref, or its branch when it kept no
ref), the answer SHALL take a slot of this host's pool as `coding-loop/FR-587`
takes one, record the old path as `rehomed_from` on the `worktree_restored`
event, and deliver the answer there. When the kept work is not in this
repository, the answer SHALL end the run `abandoned` with a reason naming the
recorded path, the slot root and the missing ref, close the run's open ask,
record an `abandoned` event, and settle the loop (`coding-loop/FR-293`), which
gives its keys back, so the change can start again. A host with no slot pool
SHALL keep `coding-loop/FR-375`.

#### Scenario: a run parked on a retired host is answered here {#coding-loop/FR-2237/S1}
- **GIVEN** a waiting run whose loop records the worktree `/nonexistent-retired-host/_loop/slots/repo-0000/1`, its branch and kept ref in this repository, and a pool of one free slot on this host
- **WHEN** the answer is delivered
- **THEN** the turn runs in the pool's slot on the run's branch with the kept diff restored, the loop records that slot as its worktree, and `worktree_restored` holds `rehomed_from` with the old path

#### Scenario: a run whose kept work is gone too is abandoned {#coding-loop/FR-2237/S2}
- **GIVEN** the waiting run of S1 whose kept ref is not in this repository
- **WHEN** the answer is delivered
- **THEN** no turn runs, the answer returns `abandoned`, the run is `abandoned` with the reason naming the old path and the ref, its ask item is closed, its loop is `abandoned` and holds no key

### Requirement: `coding-loop/FR-2239` - `stop --release` frees a loop that ended waiting

`mix lagrange.loop stop --loop ID --release [--reason TEXT] [--by WHO]`
SHALL, when `ID` names exactly one loop of this repository and that loop
ended `waiting`, end each waiting run of the loop `abandoned` with the reason
`answered by stop by WHO[: TEXT]`, close each run's open ask, and then do what
`coding-loop/FR-395` does after the unit stopped: finish the loop `stopped`,
give its keys back, record its `loop_ended` and `intervention` events, place
the `--hold` when given and drop the claim. No unit is stopped. Without
`--release` the command SHALL keep refusing a loop that ended, changing nothing
(`coding-loop/FR-395/S4`).

#### Scenario: a loop that ended waiting is released {#coding-loop/FR-2239/S1}
- **GIVEN** a loop that ended `waiting` with one waiting run and its open ask
- **WHEN** `stop --loop <id> --release --reason "host retired"` runs
- **THEN** it exits 0, the loop is `stopped` and holds no key, the run is `abandoned` with `answered by stop by person: host retired`, its ask item is closed and one `intervention` event with the command `stop` is recorded

#### Scenario: without `--release` nothing changes {#coding-loop/FR-2239/S2}
- **GIVEN** the loop of S1
- **WHEN** `stop --loop <id>` runs
- **THEN** it exits 1 saying the loop already ended `waiting`, the run still waits and the loop keeps its keys

### Requirement: `coding-loop/FR-791` - a loop-state commit is judged by its metadata alone

When `Gatehouse.CommitGate` judges a staged tree for `GATEHOUSE_ACTOR`
`orchestrator` and that tree differs from HEAD's tree only in
`openspec/changes/<change>/.openspec.yaml` files of open changes, and in each
only in the keys `priority`, `hold` and `hold_by`, it SHALL run no step of
the product's precommit gate. It SHALL check that each such file parses
through the product's dialect (`verification/FR-1024`) and that every other
key is unchanged, SHALL record a green `precommit` verdict on the tree whose
reason names the changes and keys, and SHALL print one line `precommit:
loop state only (priority of CHANGE); no product step runs`. A file that does
not parse SHALL refuse the commit naming the file. Any other difference, any
other actor, and `gates: [loop_state_commits: :full]` SHALL run the whole gate
as `testing/FR-1344` says. `mix lagrange.loop priority` SHALL keep committing
through the hooks (`coding-loop/FR-055`).

#### Scenario: a priority commit runs no product step {#coding-loop/FR-791/S1}
- **GIVEN** a product whose precommit gate has a step that writes a marker file when it runs, and an open change C
- **WHEN** the orchestrator runs `mix lagrange.loop priority C 3 --by orchestrator`
- **THEN** the commit is made with the trailer `Priority-Set-By: orchestrator`, the marker file does not exist, and the verdicts file holds a green row for the tree naming `priority of C`

#### Scenario: another file in the tree runs the whole gate {#coding-loop/FR-791/S2}
- **GIVEN** the product of S1 and a staged tree that changes C's `priority:` and one line of `lib/a.ex`
- **WHEN** the orchestrator commits it
- **THEN** the marker step runs

#### Scenario: another key of the metadata runs the whole gate {#coding-loop/FR-791/S3}
- **GIVEN** the product of S1 and a staged tree that changes C's `priority:` and its `status:`
- **WHEN** the orchestrator commits it
- **THEN** the marker step runs

#### Scenario: an agent's priority-only commit runs the whole gate {#coding-loop/FR-791/S4}
- **GIVEN** the product of S1 and a staged tree that changes only C's `priority:`
- **WHEN** a commit is made with `GATEHOUSE_ACTOR=agent`
- **THEN** the marker step runs

#### Scenario: broken metadata is refused {#coding-loop/FR-791/S5}
- **GIVEN** a staged tree whose only change leaves C's `.openspec.yaml` unparseable
- **WHEN** the orchestrator commits it
- **THEN** the commit is refused naming the file, and no product step runs

### Requirement: `coding-loop/FR-2184` - the loop's weights, limit families and effort checks come from the model table

The default weights of `coding-loop/FR-453` SHALL be `Lagrange.Models.shares/0`, the reference family's prices as shares of its input price, over five classes: `input`, `cache_creation` (five-minute writes), `cache_creation_1h`, `cache_read` and `output`. A call whose writes the stream does not split by TTL SHALL weigh them as five-minute writes. `loop: [budget: [weights:]]` SHALL keep overriding any class, and SHALL accept the four keys it accepts today. The `session_spend` and `change_spend` defaults SHALL be rescaled by the ratio of new to old weighted tokens over the recorded week of coder calls named in design.md, Evidence, so that week's calls total the same multiple of each wall within 2%.

`Lagrange.Loop.Agent.Stream` SHALL classify a refusal by its rate-limit type through `Lagrange.Models.limit_family/1`: a type naming a known family SHALL give that family, `seven_day` SHALL give a whole-account weekly hold, and a type the table does not know, or a refusal read from text alone, SHALL be classified as it is today. Loop config load SHALL refuse a model entry whose `effort` the model's row does not accept, naming the role and the accepted efforts, and SHALL log a warning, not refuse, for a model the table does not know.

#### Scenario: default weights are the reference shares {#coding-loop/FR-2184/S1}
- **GIVEN** the shipped table with opus at input 4, output 20, cache read 0.20, five-minute write 5 and one-hour write 8
- **WHEN** `Lagrange.Loop.Weights.defaults/0` is read
- **THEN** it returns input 1.0, cache_creation 1.25, cache_creation_1h 2.0, cache_read 0.05 and output 5.0

#### Scenario: the walls fall at the same point for the recorded week {#coding-loop/FR-2184/S2}
- **GIVEN** the recorded week's class totals of design.md, Evidence
- **WHEN** they are weighed with the old weights against the old `session_spend`, and with the new weights against the new one
- **THEN** the two multiples of the wall differ by at most 2%

#### Scenario: a family's weekly refusal names its family {#coding-loop/FR-2184/S3}
- **GIVEN** a rejection event with rate-limit type `seven_day_sonnet`
- **WHEN** the stream classifies it
- **THEN** it is a weekly refusal for family `sonnet`, and `seven_day` alone gives a whole-account weekly refusal

#### Scenario: an effort the model lacks is refused at load {#coding-loop/FR-2184/S4}
- **GIVEN** `loop: [models: [mechanical: [model: "haiku", effort: "xhigh"]]]` and a haiku row without `xhigh`
- **WHEN** the configuration loads
- **THEN** it raises naming `mechanical` and the efforts haiku accepts, and a `model: "claude-opus-9"` entry loads with a warning

### Requirement: `coding-loop/FR-417` - the watch reads its view's Mix tasks once per commit

When the watch withdraws the waiting runs whose task the picker now skips
(`coding-loop/FR-248`), it SHALL read the Mix tasks its view defines
(`verification/FR-1178`) at most once per commit of the view, and SHALL use
that reading for every waiting run of the tick and for each later tick on the
same commit. A tick on another commit SHALL read them again. A pick on any
tree other than the watch's view SHALL read that tree on every call, as
before. A tick that reads a base SHALL open each `.openspec.yaml`, `tasks.md`
and `contract.yaml` of that base at most once. The parsed metadata and
contracts SHALL be kept by their content outside the watch's process, so a
restarted watch parses only a text it has not seen.

#### Scenario: five waiting runs, one reading {#coding-loop/FR-417/S1}
- **GIVEN** a fixture repository with five waiting runs of one change, and a `git` first on the PATH that counts its calls by subcommand
- **WHEN** the watch ticks once
- **THEN** `git grep` ran 2 times, not 10

#### Scenario: an unmoved base reads nothing {#coding-loop/FR-417/S2}
- **GIVEN** the state after S1
- **WHEN** the watch ticks again and the base commit has not moved
- **THEN** `git grep` ran 0 times in that tick

#### Scenario: a new commit is read again {#coding-loop/FR-417/S3}
- **GIVEN** a waiting run whose task's Verify names `mix fixture.check`, which the base defines, and one tick read that base
- **WHEN** the base moves to a commit that deletes the file defining that task and the watch ticks
- **THEN** the run is withdrawn with a reason naming `fixture.check`

#### Scenario: a lane worktree is read each time {#coding-loop/FR-417/S4}
- **GIVEN** a lane worktree whose task's Verify names `mix fixture.new`, which no file defines, and one pick of it that skipped the task
- **WHEN** an untracked file defining that task is written and the worktree is picked again
- **THEN** the second pick runs the task

#### Scenario: a first tick opens each file once {#coding-loop/FR-417/S5}
- **GIVEN** a fixture repository with eight changes, each depending on the ones before it
- **WHEN** a new watch ticks for the first time
- **THEN** each change's `.openspec.yaml`, `tasks.md` and `contract.yaml` was opened exactly once

#### Scenario: a restart parses only what changed {#coding-loop/FR-417/S6}
- **GIVEN** metadata that an earlier process read and kept
- **WHEN** a new process reads the same text and then a changed text
- **THEN** the YAML parser ran for the changed text only

### Requirement: `coding-loop/FR-418` - a tick reports where its time went

Each watch tick SHALL end its summary line with its wall time and the wall
time of each phase in whole milliseconds: reading the base (the pin, the fetch
and the settings), refreshing the view, withdrawing waiting runs and starting
loops. A phase the tick did not reach SHALL be left out.

#### Scenario: the phases are named {#coding-loop/FR-418/S1}
- **GIVEN** a fixture repository with one waiting run and an injected clock that moves 5 ms on each reading
- **WHEN** the watch ticks once
- **THEN** the summary line holds `tick` and `base`, `view`, `withdraw` and `start`, each with a whole number of ms, and the phases add up to no more than the tick

### Requirement: `coding-loop/FR-10010` - the watch keeps its wait items and crash alerts with one read per tick

The watch SHALL keep its `wait:`, `crashed:` and `orphaned:` items each with one read of the open items, the missing ones opened in one insert, a changed reason revised, and every other item under the prefix closed in one update. The number of reads SHALL NOT grow with the number of waiting changes.

#### Scenario: an unchanged tick reads once {#coding-loop/FR-10010/S1}
- **GIVEN** 10, then 1000 changes waiting with unchanged reasons
- **WHEN** the watch records its waits
- **THEN** each record costs one store query

#### Scenario: a tick opens, revises and closes in batches {#coding-loop/FR-10010/S2}
- **GIVEN** five open wait items and a tick whose waits keep one, change the reason of another and add a new one
- **WHEN** the watch records its waits
- **THEN** exactly the three wanted items are open with the wanted reasons, and the crash alerts of 200 changes cost the queries of one

### Requirement: `coding-loop/FR-2259` - a same-ask hold on a usage-limit refusal lifts at its window

A same-ask hold (`coding-loop/FR-286`) whose ask is a usage-limit refusal naming `until TIME` SHALL record TIME as its `until`. Each watch tick SHALL lift such a hold once TIME has passed, TIME read from the hold's reason when it has no `until`, with `lifted_by: window`, a `lifted` event naming the hold and TIME, and a log line. The runs are retried once; only a refusal naming a later window SHALL hold the change again. A same-ask hold on any other ask SHALL stay until resumed.

#### Scenario: the window passes {#coding-loop/FR-2259/S1}
- **GIVEN** three runs of change C parked on `limit refused: ... until 2026-12-10T13:00Z`
- **WHEN** the watch ticks at 12:59:59, then at 13:00:00
- **THEN** the hold stands at the first, is lifted at the second with a `lifted` event, and the same runs place no new hold

#### Scenario: an older hold and a later window {#coding-loop/FR-2259/S2}
- **GIVEN** a same-ask hold placed with no `until` whose reason names the window, or runs refused again naming a later window
- **WHEN** the watch ticks past the window
- **THEN** the older hold lifts, and the later refusal holds the change until its own window

### Requirement: `coding-loop/FR-2260` - a crash breaker retries once on new code

Past the crash limit (`coding-loop/FR-326`), when the newest loop of a change ended in a platform crash recorded under another code identity than the watch runs, or under none, the watch SHALL start the change once more from its branch and close the crash item. A platform crash on the code the watch runs SHALL keep the breaker and its item.

#### Scenario: new code retries, a crash on it keeps the breaker {#coding-loop/FR-2260/S1}
- **GIVEN** three platform crashes of change C under code A
- **WHEN** the watch ticks under A, then under B, and the started loop crashes under B
- **THEN** nothing starts under A, C starts once under B, and the next tick under B starts nothing and keeps one crash item

### Requirement: `coding-loop/FR-2261` - gc ends a loop row whose runner is gone and that holds no lease

`mix lagrange.loop gc` SHALL end `failed` each loop of the repository with no outcome whose owner is not alive and that holds no lease, recording an `orphaned` event with the owner and `by: gc` and reaping its open runs, and SHALL print `closed: loop ID`. A loop that holds a lease or whose owner lives SHALL stay.

#### Scenario: a dead loop row ends, a leased one stays {#coding-loop/FR-2261/S1}
- **GIVEN** a loop whose owner process is gone and holds no lease, one whose owner is gone but holds a lease, and one whose owner lives
- **WHEN** gc runs
- **THEN** the first ends `failed` with an `orphaned` event by gc, and the other two keep no outcome

### Requirement: `coding-loop/FR-2262` - the steward closes run_ended and orphaned items by rule

When a policy entry of a repository takes `item` rows, the steward pass SHALL read the open `run_ended` and `orphaned` items of the loop repositories the repository's ask rows name, each as a row with `row: item`, its `kind`, `key`, `change` and `loop`. The close rules `run_ended` and `orphaned` SHALL close an item once its change has landed (`coding-loop/FR-1879`) or a code loop of its change started after the item's loop; `run_ended` SHALL also close an item an open `orphaned` item of its change carries, and SHALL leave an item whose loop has a run waiting on an ask. On the host the close SHALL close the item with its reason.

#### Scenario: a run_ended item {#coding-loop/FR-2262/S1}
- **GIVEN** a `run_ended` item of loop L of change C
- **WHEN** the rule reads it with no later loop, then after a later loop of C started, or with an `orphaned` item of C open and no run of L waiting
- **THEN** it stays at first and closes after, naming the later loop or the orphaned item

#### Scenario: an orphaned item {#coding-loop/FR-2262/S2}
- **GIVEN** an `orphaned` item of loop L of change C
- **WHEN** a later loop of C starts
- **THEN** the rule closes it

#### Scenario: a pass closes the item {#coding-loop/FR-2262/S3}
- **GIVEN** a close entry with `trigger: [row: "item", kind: "run_ended"]` and `rule: "run_ended"`, past its shadow pass
- **WHEN** the steward passes over a `run_ended` item a later loop carries
- **THEN** the close is sent for the item, and the host closes it with the reason

### Requirement: `coding-loop/FR-476` - a stalled change starts again once its base moved, after a cool-down, a bounded number of times

When the newest code loop of an approved change, refused and orphaned
loops aside, ended `stalled`, the watch SHALL NOT count the change as
finished for `coding-loop/FR-015` once three conditions hold: the base
commit the watch reads contains the stall's base and differs from it, or
the tree of the change's directory at that commit differs from its tree
at the stall's base; `loop: [health: [stall_cooldown_minutes:]]` (default
30) have passed since the stall; and fewer than `loop: [health:
[stall_retries:]]` (default 2) loops of the change were started again
after a stall with the same task and finding as this one
(`coding-loop/FR-478`). The stall's base SHALL be the base commit the
stalled loop's branch contained when it stalled, recorded with the stall,
or the loop's start commit for a stall recorded without one. A start this
rule allows SHALL pass the same pause, claims, holds, limits and locks as
any start, and its start event SHALL name the stalled loop and the
retry's number. Each setting SHALL be a whole number of 0 or more, and
loading another value SHALL fail naming the key. See design.md D1 to D5.

#### Scenario: the base moved past the stall and the cool-down passed {#coding-loop/FR-476/S1}
- **GIVEN** approved change C whose only code loop L stalled on task 2.1 at base commit A 40 minutes ago, the watch reading main at B where B contains A, and the defaults
- **WHEN** the watch ticks
- **THEN** a new loop of C starts from L's branch and its start event names L and retry 1 of 2

#### Scenario: the base has not moved {#coding-loop/FR-476/S2}
- **GIVEN** the same stall, the watch reading main at A, and C's directory unchanged
- **WHEN** the watch ticks
- **THEN** no loop of C starts and C waits with "retries when main moves past" and A's short sha

#### Scenario: the base moved inside the cool-down {#coding-loop/FR-476/S3}
- **GIVEN** the same stall 10 minutes ago and the watch reading main at B containing A
- **WHEN** the watch ticks
- **THEN** no loop of C starts and C waits with "retries at" and the time 30 minutes after the stall

#### Scenario: a rewritten base with a changed change directory {#coding-loop/FR-476/S4}
- **GIVEN** the stall 40 minutes ago at A, the watch reading main at B that does not contain A, and C's directory tree at B differing from its tree at A
- **WHEN** the watch ticks
- **THEN** a new loop of C starts as in S1

#### Scenario: a setting that is not a whole number {#coding-loop/FR-476/S5}
- **GIVEN** a `.gatehouse.exs` with `loop: [health: [stall_retries: -1]]`
- **WHEN** the loop config loads
- **THEN** loading fails and the message names `stall_retries`

### Requirement: `coding-loop/FR-477` - the retried loop's first turn carries the stall's finding

The first coder turn on the stalled task of a loop started by
`coding-loop/FR-476` SHALL carry a section that names the stalled loop's
short id, the task, the stall's finding as recorded and the move from the
stall's base to the commit the watch read. No later turn of that task and
no turn of another task SHALL carry it. The loop SHALL start from the
stalled loop's branch when that branch exists, and from the base
otherwise.

#### Scenario: the finding reaches the coder {#coding-loop/FR-477/S1}
- **GIVEN** loop L of C stalled on task 2.1 with finding "gate red: shard consolidation race" at base A, and the watch starting C again at B
- **WHEN** the new loop's first coder turn on 2.1 is built
- **THEN** its prompt holds one earlier-stall section naming L, 2.1, the finding and A and B, and its second turn holds none

#### Scenario: the stalled branch is gone {#coding-loop/FR-477/S2}
- **GIVEN** the same stall and L's branch deleted
- **WHEN** the watch starts C again
- **THEN** the loop's branch is cut from the base and its first turn still carries the section

### Requirement: `coding-loop/FR-478` - a stall repeated after its retries asks a person once

The count of `coding-loop/FR-476` SHALL take the newest code loops of the
change, refused and orphaned ones aside, that ended `stalled` on the same
task with the same finding, ids and numbers aside as asks fold under
`coding-loop/FR-313`; a stall on another task or with another finding
SHALL start a new count. When that count exceeds `stall_retries`, the
watch SHALL NOT start the change again until the base moves past the newest
stall's base (`coding-loop/FR-570`) and SHALL keep one inbox item
addressed to the person, opened through the alert path that runs
`on_wait` once, naming the change, the task, the count, the first line of
the finding and the command `mix lagrange.loop run CHANGE --from RUN`.
The item SHALL close once the change is no longer approved on the base or
a new loop of it starts. See design.md D6 and D7.

#### Scenario: the same stall after two retries {#coding-loop/FR-478/S1}
- **GIVEN** change C whose three newest code loops stalled on task 2.1 with findings that differ only in a sha, and `stall_retries: 2`
- **WHEN** the watch ticks twice with main moved past every stall but the newest
- **THEN** no loop of C starts, one open item for the person names C, 2.1, the count 3 and the run command, and `on_wait` ran once

#### Scenario: a stall on another task is a new count {#coding-loop/FR-478/S2}
- **GIVEN** change C whose loop stalled on 2.1, was retried, and whose retry stalled on 3.1
- **WHEN** the watch ticks with main moved past the second stall and the cool-down passed
- **THEN** a loop of C starts and its start event names retry 1 of 2

#### Scenario: no retries asks at the first stall {#coding-loop/FR-478/S3}
- **GIVEN** `stall_retries: 0` and change C whose only loop stalled
- **WHEN** the watch ticks
- **THEN** no loop of C starts and one item for the person names C

#### Scenario: a run by hand closes the ask {#coding-loop/FR-478/S4}
- **GIVEN** the item of S1 and a new loop of C started with `mix lagrange.loop run C --from RUN`
- **WHEN** the watch ticks
- **THEN** the item is closed

### Requirement: `coding-loop/FR-479` - a stalled change's wait line names what it waits for

The wait line of a change held by `coding-loop/FR-476` or
`coding-loop/FR-478`, and the blocker text of each change waiting on it
through `depends_on`, SHALL name the stalled loop's short id and which of
three cases holds: "stalled; retries when BASE moves past SHORT (retry N
of M)" while the base has not moved, "stalled; retries at TIME (retry N of
M)" while the cool-down runs, and "stalled M of M; asks a person" once the
stall is final, where BASE is the watch's base ref, SHORT the stall's base,
N the next retry's number and M `stall_retries`.

#### Scenario: the three cases and a dependant {#coding-loop/FR-479/S1}
- **GIVEN** approved changes C1 waiting for a base move, C2 inside its cool-down and C3 final, `stall_retries: 2`, and approved change D depending on C1
- **WHEN** the watch ticks
- **THEN** C1 waits with "stalled; retries when main moves past" and its short sha and "(retry 1 of 2)", C2 with "stalled; retries at", C3 with "stalled 2 of 2; asks a person", and D's line names C1 with C1's case

### Requirement: `coding-loop/FR-807` - the brief tells the coder whether the change has a contract

The handoff the loop builds for a coder SHALL state whether the change has a contract: `Contract: none (skip_specs)` when the change's metadata has `skip_specs: true` and no `contract.yaml`, `Contract: none` for any other change with no `contract.yaml`, and `Contract: present` otherwise. It SHALL add `Resources: none` when the change has no contract or its contract declares no resources.

#### Scenario: a skip_specs change {#coding-loop/FR-807/S1}
- **GIVEN** a change with `skip_specs: true` and no `contract.yaml`
- **WHEN** the handoff is built
- **THEN** it holds the lines `Contract: none (skip_specs)` and `Resources: none`

#### Scenario: a change with a contract {#coding-loop/FR-807/S2}
- **GIVEN** a change with a `contract.yaml` that declares one resource
- **WHEN** the handoff is built
- **THEN** it holds `Contract: present` and no `Resources: none` line

### Requirement: `coding-loop/FR-808` - a change with no contract never asks for a contract approval

When a change has no contract and no resources, the ask check SHALL refuse a coder's ask that requests a contract approval, reapproval or amendment as malformed. It SHALL NOT park the run or open an orchestrator item. It SHALL send the run back to the coder with the reason `this change has no contract and no resources; there is nothing to approve`, and record `ask_refused` with the ask text. A change that has a contract SHALL be unaffected.

#### Scenario: a reapproval ask on a contractless change {#coding-loop/FR-808/S1}
- **GIVEN** change 217 with `skip_specs: true` and no contract, and a coder ask "request orchestrator contract reapproval of contract.yaml"
- **WHEN** the ask is checked
- **THEN** it is refused with the reason, `ask_refused` is recorded, no item is opened and the run goes back to the coder

#### Scenario: the same ask on a change with a contract {#coding-loop/FR-808/S2}
- **GIVEN** a change with a `contract.yaml`
- **WHEN** the coder asks for its reapproval in a `blocked` of an escalation kind
- **THEN** the run parks and an orchestrator item is opened as before

#### Scenario: a passing mention is not refused {#coding-loop/FR-808/S3}
- **GIVEN** a contractless change and a `blocked` of an escalation kind reading "task 1.1 missing", which mentions the word contract only in passing
- **WHEN** the ask is checked
- **THEN** the run parks as before

### Requirement: `coding-loop/FR-552` - every unit that runs a loop, a turn or a gate on the host counts against the turn limit

The runs in flight that the watch takes from the turn limit
(`coding-loop/FR-321`) SHALL be every active service or scope unit of the
owner's user manager in `lagrange-runs.slice`, and every other active unit
whose name begins `lagrange-loop-` or `lagrange-gate-` except a watch's
own service unit, each unit counted once, plus this watch's live loops that
run outside any unit. When the watch waits on the limit, its wait line
SHALL name the runs in flight by kind: `loop` for a unit the watch
started, `gate` for a `lagrange-gate-` unit, the word after
`lagrange-loop-` for any other loop unit, and `other` for the rest.

#### Scenario: hand-started units fill the limit {#coding-loop/FR-552/S1}
- **GIVEN** a limit of 18 and active units `lagrange-loop-<8 hex>` 9 times, `lagrange-loop-resume-<id>` 5 times, `lagrange-loop-rerun-<id>` 3 times and `lagrange-loop-answer-<id>` once, all in `lagrange-runs.slice`
- **WHEN** the watch ticks with startable changes
- **THEN** it starts nothing, and its wait line reads 18 of 18 in flight: 9 loop, 5 resume, 3 rerun, 1 answer

#### Scenario: a loop unit outside the slice counts {#coding-loop/FR-552/S2}
- **GIVEN** a limit of 4, 2 watch loop units, and an active `lagrange-loop-resume-<id>.service` outside `lagrange-runs.slice`
- **WHEN** the watch ticks with startable changes
- **THEN** it starts one loop

#### Scenario: the watch's own unit does not count {#coding-loop/FR-552/S3}
- **GIVEN** a limit of 2, the watch's service unit `lagrange-loop-<checkout>` outside the slice, and no other unit
- **WHEN** the watch ticks with startable changes
- **THEN** it starts two loops

#### Scenario: a staging gate scope counts {#coding-loop/FR-552/S4}
- **GIVEN** a limit of 2, one watch loop unit and an active `lagrange-gate-<head>-<time>.scope` in the slice
- **WHEN** the watch ticks with startable changes
- **THEN** it starts nothing, and its wait line names 1 loop and 1 gate

#### Scenario: a unit is counted once {#coding-loop/FR-552/S5}
- **GIVEN** a limit of 3 and two watch loop units, each listed both by the slice and by its name
- **WHEN** the watch ticks with startable changes
- **THEN** it starts one loop

### Requirement: `coding-loop/FR-553` - a run started outside the watch takes a slot or waits for one

A loop run started outside the watch SHALL run in a scope unit of
`lagrange-runs.slice` named `lagrange-loop-run-<id>`, so
`coding-loop/FR-552` counts it while it runs, and SHALL wait for a slot
before it starts, oldest waiter first. An answer to a parked run, by
`answer` or by a decision, SHALL be recorded and delivered by the watch
(`coding-loop/FR-462`); when the room is 0, `answer` SHALL print one
line naming the runs in flight and the limit. With `--no-wait` and no
room, `run` and `answer` SHALL exit 75 after that line, and `answer`
SHALL record nothing. A decided run's item SHALL read `queued` under
`delivery` until a delivery unit takes it.

#### Scenario: an answer waits for a slot {#coding-loop/FR-553/S1}
- **GIVEN** a limit of 2, two loop units, and a parked run R
- **WHEN** a person runs `mix lagrange.loop answer R TEXT` and then one loop unit ends
- **THEN** the command prints a line naming 2 of 2 in flight and `answer recorded`, the watch starts no delivery while both units run, and it starts R's delivery unit after one ends

#### Scenario: no wait {#coding-loop/FR-553/S2}
- **GIVEN** the state of S1 before a unit ends
- **WHEN** a person runs `mix lagrange.loop answer R TEXT --no-wait`
- **THEN** the command exits 75 after the line, and R is still parked

#### Scenario: a hand-started run is counted while it runs {#coding-loop/FR-553/S3}
- **GIVEN** a limit of 2 and no unit
- **WHEN** a person runs `mix lagrange.loop run C` and the watch ticks during its first turn
- **THEN** the run's scope unit `lagrange-loop-run-<id>` is in `lagrange-runs.slice`, and the watch starts one loop

#### Scenario: a decided run's answer is queued {#coding-loop/FR-553/S4}
- **GIVEN** a limit of 1, one loop unit, and a parked run R whose item a person answers
- **WHEN** the decision is applied
- **THEN** the decision is recorded, R's item reads `queued`, no delivery starts while the loop unit runs, and R's delivery unit starts after it ends

### Requirement: `coding-loop/FR-008` — a loop outlives the terminal that started it

`mix lagrange.loop run CHANGE --unit` SHALL start the loop as a unit that
does not end with the terminal or the SSH connection that started it
(`coding-loop/FR-662`), print its name and return. `status` SHALL show
the loop as running. `mix lagrange.loop stop --loop ID` SHALL end it as
`coding-loop/FR-395` states. The loop, its worktrees, its database and
its coder SHALL all be on one machine; nothing of a run SHALL live on
the machine a person drives it from.

#### Scenario: the connection drops {#coding-loop/FR-008/S1}
- **GIVEN** a person who ran `mix lagrange.loop run C --unit` over SSH
- **WHEN** the SSH connection closes while a task's coder turn is running
- **THEN** the turn finishes, its check runs, and a later `status` over a new connection shows the loop going on

### Requirement: `coding-loop/FR-009` — a person's chat drives the loop through its MCP server, and a coder cannot

`mix lagrange.loop mcp` SHALL serve the loop over MCP on standard input
and output, so a person's agent chat can start it over SSH without an
open port. Its tools SHALL be every `mix lagrange.loop` subcommand except
`mcp` and `setup`, each doing what the command line does. A coder's
session SHALL NOT reach this server. A command that decides (`answer`,
`approve`, `priority`, `pause`, `resume`, `deploy`, `escalate`, `accept`,
`reject`) SHALL take `--by orchestrator` when the chat acts without the
person's words, and its run event SHALL name the actor, `person` or
`orchestrator`. Each running `mcp` server SHALL hold a row in the loop's
database for as long as its process lives; while one does, an
orchestrator is present (`coding-loop/FR-054`), and `status` SHALL say
so.

#### Scenario: a chat answers an ask {#coding-loop/FR-009/S1}
- **GIVEN** a run waiting on an ask, and a chat connected to `mix lagrange.loop mcp` through SSH
- **WHEN** the chat calls the answer tool for that run with the person's words
- **THEN** the run resumes its coder's session with those words, as `mix lagrange.loop answer` would

#### Scenario: a coder cannot answer its own ask {#coding-loop/FR-009/S2}
- **GIVEN** a product whose project MCP settings name `mix lagrange.loop mcp`
- **WHEN** the loop starts a coder in that product's worktree
- **THEN** the coder's session lists none of the loop's tools

#### Scenario: the orchestrator's presence and acts {#coding-loop/FR-009/S3}
- **GIVEN** a chat connected to `mix lagrange.loop mcp`
- **WHEN** it calls `pause` for loop L with `--by orchestrator`, and its connection then closes
- **THEN** `log` names the pause's actor `orchestrator`, `status` showed an orchestrator present before the close and none after it

### Requirement: `coding-loop/FR-010` — an item for the person tells them

When an item addressed to the person (`coding-loop/FR-054`) opens, the
loop SHALL run the product's configured `on_wait` command with the run,
the task, the ask, the reason it is the person's and the path of any
change request as JSON on its standard input. An item addressed to the
orchestrator SHALL NOT run `on_wait`. A failing or missing command SHALL
be a run event and SHALL NOT stop the loop.

#### Scenario: a change request reaches the person {#coding-loop/FR-010/S1}
- **GIVEN** `on_wait` set to a command that keeps its input
- **WHEN** the coder of task 2.1 files a change request naming a requirement already archived under `openspec/specs/`
- **THEN** the command received the run, task 2.1, the ask, the archived requirement as the reason and the request's path, and task 2.2's run started

#### Scenario: a broken notifier does not stop the loop {#coding-loop/FR-010/S2}
- **GIVEN** `on_wait` set to a command that exits non-zero
- **WHEN** a change request naming a file outside its change opens an item for the person
- **THEN** the log holds the failure as a run event, and the next open task's run starts

### Requirement: `coding-loop/FR-011` — a paused loop finishes its turn and starts nothing

A hold SHALL name its target (`all` for one repository, a change, a
provider, or a target another requirement names), its reason, who or what
set it and when, and what lifts it: a `resume`, a time, or an event.
`status` SHALL list every hold. `mix lagrange.loop pause` SHALL hold every
start of an agent the watch makes (`coding-loop/FR-12296`), `--change
NAME` one change (`coding-loop/FR-436`), and `--provider` one credential.
Pausing twice and resuming what runs SHALL change nothing. `resume` SHALL
refuse an agent actor.

#### Scenario: an agent resumes {#coding-loop/FR-011/S4}
- **GIVEN** a loop a person paused
- **WHEN** `resume` runs for it with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses, and the loop stays paused

### Requirement: `coding-loop/FR-012` — the machine's limits hold the next turn, never the current one

`mix lagrange.loop limits` SHALL show and set the most loops the watch
runs at once on the machine; an unset limit SHALL show the default of
`coding-loop/FR-321`, marked as a default. The loop SHALL start a coder
turn only when the `lanes:` of its host or account leave room
(`coding-loop/FR-140`), and otherwise wait, marked in `status` with what
holds it. Neither limit SHALL cut short a turn in progress. A loop's wait for a
turn slot or a gate check's wait for a heavy-run slot (`testing/FR-935`)
SHALL last at most 60 minutes. When a turn slot wait runs out the loop
SHALL record the wait as a run event naming what held it, keep its
branch, and exit with status 75, and its unit (`coding-loop/FR-262`)
SHALL start it again from that branch. When a gate check's heavy-run
wait runs out, the check's own run SHALL exit 75 as before, and the loop
SHALL record the wait as a run event naming what held it, keep its
branch and park `waiting` on the seat (`coding-loop/FR-1511`).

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
- **THEN** each records one event naming what held it and keeps its branch; the turn slot's loop and the heavy-run slot's run exit 75, and the gate check's loop parks `waiting` on `heavy_run` instead of exiting; a wait released before the bound continues the loop

### Requirement: `coding-loop/FR-013` — a spent subscription pauses its account's loops, it does not fail the task

When a coder, reviewer or planner session ends refused for `:rate_limit` or
`:quota` (`model-access/FR-066`), whether the agent CLI wrote a structured
refusal or only printed its usage limit line and exited, the loop SHALL NOT
count the turn against the task's repair bound and SHALL NOT end as harness
fault. It SHALL hold the refused turn's account until the refusal's reset
time, or for the configured `limit_wait` when the refusal names none, so that
no loop on the host starts a session on that account (`coding-loop/FR-011`),
and SHALL NOT hold another account. An account is the agent CLI's
configuration directory (`CLAUDE_CONFIG_DIR`, else `~/.claude`), where its
sign-in and its usage limit live; with a pool (`coding-loop/FR-240`) a refused
new session starts again at once on another account. A reset already past
SHALL retry at once. When every account the turn may use is held, the turn
SHALL start no session and SHALL never wait in place: it SHALL end at once as
refused, the coder's run parked with the ask `limit refused: ` and the time
the hold ends, its turn slot and its loop slot freed, and a reviewer's finish
SHALL end the run without a person's question. The loop SHALL open a notice
for the orchestrator (`coding-loop/FR-054`) with the reason and the time the
hold ends. The watch's settle pass (`coding-loop/FR-1927`) SHALL run one probe
session (one turn, no tools, the fallback model, through the same accounts and
holds) on a tick where a run parked by a refusal has waited its settle age,
and SHALL retry those runs only when the probe ended with an answer and no
refusal; a refused probe holds its account as a refused turn does. A turn
refused three times in a row with a reset already past (from a rejected
`rate_limit_event` or read from the result text), each retried at once,
SHALL end as a harness fault and a notice naming the refusal's text.
With providers declared the hold is the refused turn's provider
(`coding-loop/FR-184`), and a `:quota` reset later than
`loop: [switch_after:]`, or none, ends the batch for the next pick
(`coding-loop/FR-185`) instead of parking its run.
A turn whose result text is the agent CLI's usage-limit line or a billing
refusal (the account cannot use its subscription), whether or not the
result is marked an error, SHALL be read as refused: `:quota` for a
billing refusal and the limit's kind otherwise. Such a turn SHALL never
count as a finished turn, a converged task or a run's result; its account
SHALL be held as above and passed over by the pool, and the notice SHALL
open within 5 minutes of the refusal, once per account and refusal.

#### Scenario: a limit mid-change {#coding-loop/FR-013/S1}
- **GIVEN** a task whose first check failed, or an agent CLI that prints "You've hit your 5-hour limit" and exits 1
- **WHEN** its repair turn is refused for `:quota` with a reset at 18:00, or the fake CLI is called
- **THEN** the turn ends at once with the run waiting on the ask `limit refused: ` naming 18:00, the task's repair count unchanged, the account held until 18:00, the orchestrator's inbox holding a notice with the reason and 18:00, no second session started and no harness fault

#### Scenario: the other loops on the account {#coding-loop/FR-013/S2}
- **GIVEN** two loops on one account
- **WHEN** a coder turn of the first is refused for `:quota`
- **THEN** the second starts no session until the same reset time and parks its run at once, and its turn in progress completes

#### Scenario: no reset time {#coding-loop/FR-013/S3}
- **GIVEN** `limit_wait` set to 10 minutes
- **WHEN** a coder turn is refused for `:rate_limit` with no reset time
- **THEN** the account is held for 10 minutes and the run is parked at once on the refusal

#### Scenario: a loop on another account keeps running {#coding-loop/FR-013/S4}
- **GIVEN** a hold for a refusal on one account and a loop running on another account
- **WHEN** the second loop starts a coder turn
- **THEN** the turn starts at once, and `status` lists the hold with the account it belongs to

#### Scenario: a refusal that repeats past its reset ends as a fault {#coding-loop/FR-013/S5}
- **GIVEN** a coder turn refused for a limit three times in a row, each with a reset already past
- **WHEN** the third refusal is read
- **THEN** the run ends as a harness fault and a notice names the refusal's text; a rejected event with a future reset parks the run instead and is never a fault

#### Scenario: a refused new session moves to another account of the pool {#coding-loop/FR-013/S6}
- **GIVEN** the pool `one` and `two` and a new-session coder turn running on `one`
- **WHEN** the turn is refused for `:quota` with a reset at 18:00
- **THEN** `one` is held until 18:00, and the turn starts again at once on `two`

#### Scenario: a billing refusal in a result not marked an error is no finished turn {#coding-loop/FR-013/S7}
- **GIVEN** the pool `one`, `two` and `three`, none held, and a coder turn on `one` whose stream ends with a result, `is_error` false, whose text says the account cannot use its Claude subscription
- **WHEN** the runner reads the turn, the turn starts again on `two`, and that turn ends with a result whose text says it hit the Claude limit
- **THEN** neither turn counts as finished and no task converges or ticks from them, `one` is held as `:quota` and `two` as refused, the turn starts again on `three`, and the orchestrator's inbox holds one notice per held account within 5 minutes

#### Scenario: the watch retries a refused run once a probe is accepted {#coding-loop/FR-013/S8}
- **GIVEN** a run parked on `limit refused: ` older than the settle age
- **WHEN** the settle pass runs with a probe the CLI refuses, then with one it answers
- **THEN** the first pass leaves the run waiting and the refused probe holds its account; the second retries the run; a tick with no such run runs no probe

#### Scenario: a refused review ends at once {#coding-loop/FR-013/S9}
- **GIVEN** a reviewer session refused for a limit, or a review on a held account
- **WHEN** the review runs
- **THEN** it answers `unknown` naming the refusal at once, starts no second session and asks no person

### Requirement: `coding-loop/FR-014` — several chats drive one loop without a race

Commands from several chats and terminals at once SHALL be decided
against the loop's database, one at a time per run. The first answer to
an ask SHALL resume the run, and each later answer SHALL be refused
naming the answer that won. A `run` of a change that has a live loop SHALL
be refused naming that loop. `pause`, `resume`, `stop` and `limits` SHALL
leave the same state however many times and from however many chats they
arrive. Each command SHALL be a run event naming whether it came from the
command line or the MCP server.

#### Scenario: two answers at once {#coding-loop/FR-014/S1}
- **GIVEN** a run waiting on an ask, and two chats connected to `mix lagrange.loop mcp`
- **WHEN** both call the answer tool for that run at the same moment
- **THEN** the coder resumes once with one answer, the other call is refused naming it, and `log` holds one answer

#### Scenario: a second start {#coding-loop/FR-014/S2}
- **GIVEN** a live loop on change C
- **WHEN** another chat starts change C
- **THEN** the start is refused naming the live loop, and no second worktree exists

### Requirement: `coding-loop/FR-037` — `status` shows what waits, and on whom

`status` SHALL show an inbox: each item that waits on a decision, oldest
first, with its addressee (`coding-loop/FR-054`), its reason (an ask, a
spent bound, a change request and the exception that sent it, or a held
breaker), and a path to its evidence (the change request's file, the
open findings, or the run's `log`). `inbox` SHALL list the same items,
`--for person` or `--for orchestrator` only the items addressed to one,
and `--wait SECONDS` SHALL return as soon as an item opens or the
seconds pass. An item SHALL leave the inbox when its run stops waiting.
The `on_wait` input (`coding-loop/FR-010`) SHALL carry the same reason
and evidence as the item. The loop's agents SHALL get none of the loop's
tools (`coding-loop/FR-009/S2`): they hand results back as files and
their sessions' final answers.

#### Scenario: an escalated change request {#coding-loop/FR-037/S1}
- **GIVEN** a change request filed in a `critical` change
- **WHEN** a person's chat calls `status`
- **THEN** the inbox lists the run addressed to the person with the reason "critical" and the request's file, and `on_wait` received the same reason and file

#### Scenario: an answered item {#coding-loop/FR-037/S2}
- **GIVEN** an inbox holding one ask
- **WHEN** a person answers it
- **THEN** the next `status` shows an empty inbox

### Requirement: `coding-loop/FR-054` — the loop's questions go to the orchestrator first

Every item the loop opens for a decision SHALL carry an addressee the
runner computes from the item alone: `person` for an item on the
escalation list, `orchestrator` for every other. The escalation items
SHALL be: a change request that names a file outside its change, a
requirement already archived under `openspec/specs/`, the principles or
the product's `openspec:` settings, that its reviewer marks as touching
tenant isolation, money, security or lost data or as contradicting
another specification, or that belongs to a `critical` change
(`coding-loop/FR-035`); a plan returned by `coding-loop/FR-027` for a
contract entry its proposal does not name, and a planned draft that
`approve --by orchestrator` refuses (`verification/FR-1008`); a landed
change's `accept` or `reject` and a `critical` change waiting for a
person's `accept` (`coding-loop/FR-043`); a held change-request breaker
(`coding-loop/FR-036`); a deploy to production or a push to a remote
that any role asks for; a start that would spend over the weekly budget
and a `budget` hold of the machine, whose lifting is the person's
(`coding-loop/FR-064`); and an item the orchestrator escalated. Until a
reviewer decides change requests (`coding-loop/FR-035`), each one SHALL
be the person's. A staging deploy, a staging deploy's failure and a
staging pause SHALL NOT be escalation items: each SHALL be an item or a
notice for the orchestrator. Where another requirement says that a run
waits on a person or parks with an ask, the item SHALL be routed by this
requirement. An item for the person SHALL run `on_wait`
(`coding-loop/FR-010`). An item for the orchestrator SHALL be queued,
listed by `inbox --for orchestrator` (`coding-loop/FR-037`), and decided
through the loop's commands with `--by orchestrator`
(`coding-loop/FR-009`); `escalate ITEM --reason TEXT` SHALL re-address
it to the person with that reason and run `on_wait`. A notice is an item
that asks no decision; it SHALL leave the inbox once listed. A command
with `--by orchestrator` that decides an item for the person SHALL be
refused, naming the escalation entry. When no orchestrator is present,
its items SHALL stay queued, each holding only the run or change it
names, and the loop SHALL go on with every other change; no step of the
loop SHALL wait on an orchestrator being present.

#### Scenario: a parked task asks the orchestrator {#coding-loop/FR-054/S1}
- **GIVEN** `on_wait` set to a command that keeps its input, and a chat connected to `mix lagrange.loop mcp`
- **WHEN** task 1.2 of a `contained` change parks on a spent bound, and the staging deploy of another landed change fails
- **THEN** `inbox --for orchestrator` lists the park with its findings and the staging failure, and `on_wait` did not run

#### Scenario: an escalation item {#coding-loop/FR-054/S2}
- **GIVEN** `on_wait` set to a command that keeps its input
- **WHEN** a coder files a change request naming a file outside its change
- **THEN** the item is addressed to the person, `on_wait` received it with that reason, and `inbox --for orchestrator` does not list it

#### Scenario: the orchestrator cannot decide the person's item {#coding-loop/FR-054/S3}
- **GIVEN** an open item addressed to the person
- **WHEN** a chat calls `decide` for it with `--by orchestrator`
- **THEN** the call is refused naming the escalation entry, and the item still waits

#### Scenario: the orchestrator escalates {#coding-loop/FR-054/S4}
- **GIVEN** an item for the orchestrator naming a park of task 2.1
- **WHEN** the chat calls `escalate` for it with the reason "the spec is ambiguous"
- **THEN** `on_wait` received the park with that reason, and `inbox --for person` lists it

#### Scenario: no orchestrator present {#coding-loop/FR-054/S5}
- **GIVEN** no `mcp` server running, and live loops on changes C and D
- **WHEN** a task of C parks on a spent bound
- **THEN** `on_wait` did not run, D's next task starts, and a chat that connects later finds the park in `inbox --for orchestrator`

### Requirement: `coding-loop/FR-1509` - A decided ask reaches its run

A `run` SHALL deliver the recorded answer of each waiting run it would hold a change on, the way a
watch tick does, before it holds; it SHALL hold a change only on a waiting run with no recorded
answer.

#### Scenario: A run resumes a decided ask {#coding-loop/FR-1509/S1}

- **WHEN** a task's run waits on an ask whose answer is recorded and `run CHANGE --from LOOP` starts with no watch running
- **THEN** the waiting run receives the answer and resumes, and no `held ... waits on` event is recorded for it

#### Scenario: An unanswered ask still holds {#coding-loop/FR-1509/S2}

- **WHEN** a task's run waits on an ask with no recorded answer
- **THEN** `run` records `held` with `waits on` that run and starts no other task of the change

### Requirement: `coding-loop/FR-1510` - A memory hold names its cause

When a step is held over its memory baseline, the hold's finding and the ask built from it SHALL
lead with the peak against the baseline and its fix; the step's report-only findings SHALL follow
under their own heading and SHALL NOT become the ask's text.

#### Scenario: A memory overrun with report findings {#coding-loop/FR-1510/S1}

- **WHEN** a step with report-only findings peaks over its memory baseline
- **THEN** the ask starts with "peaked at" and `mix gatehouse.memory --write`, and contains no report-only finding before it

### Requirement: `coding-loop/FR-1511` - A seat wait parks, it does not end the loop

A loop whose gate wait for the heavy seat runs out SHALL park as `waiting` on the seat with an
orchestrator item, and the next watch tick or `run --from` of the loop SHALL resume its gate; the
loop SHALL NOT end with exit 75.

#### Scenario: The heavy seat is held past the wait {#coding-loop/FR-1511/S1}

- **WHEN** another run holds the heavy seat past the loop's heavy wait
- **THEN** the loop records `waiting` on `heavy_run`, opens an orchestrator item, keeps its slot, and a later `run --from` resumes the gate

### Requirement: `coding-loop/FR-1541` - A rerun of a parked finish lands its work

A `run CHANGE --from LOOP` of a loop that ended `finish_parked` SHALL run the finish of the work
its branch holds and SHALL end `converged` only after that work lands or parks again.

#### Scenario: A parked finish is rerun {#coding-loop/FR-1541/S1}

- **WHEN** a loop ended `finish_parked` with every task ticked and `run CHANGE --from LOOP` starts
- **THEN** the run merges the base, runs the landing gates and lands the branch, or records `finish_parked` again; it records no `converged` with the branch unlanded

### Requirement: `coding-loop/FR-1542` - Generated files never park a finish

When the finish's merge of the base conflicts only in files the gates generate
(`openspec/changes/archive/INDEX.tsv`, `openspec/specs/obligations.lock`), the finish SHALL
regenerate them with their writers and continue, without a repair turn.

#### Scenario: Two archives land on one base {#coding-loop/FR-1542/S1}

- **WHEN** the base gained an archive row after the branch archived its change
- **THEN** the finish regenerates the archive index, records no `land_conflict`, and the landing prepush runs

### Requirement: `coding-loop/FR-1543` - The finish rehearses a stale tree again

After the finish merges its base, when the change's rehearsal record names another tree of
`packages/lagrange_loop/lib`, the finish SHALL rehearse the change again on the loop host and
commit the record before the landing prepush.

#### Scenario: The base changes the loop's code {#coding-loop/FR-1543/S1}

- **WHEN** the merged base changes `packages/lagrange_loop/lib` and the change carries a rehearsal record
- **THEN** the finish writes a fresh rehearsal record and the landing prepush passes `loop.rehearsal`

### Requirement: `coding-loop/FR-1544` - An empty repair is not a repair

A landing repair turn (a repair of the landing's merge conflict, landing gate or review
findings) whose commit changes no file SHALL count as a failed repair round, and the next
round's ask SHALL name the empty commit. A repair of the finish gate keeps its own rule.

#### Scenario: A repair commits nothing {#coding-loop/FR-1544/S1}

- **WHEN** a landing repair turn ends with a commit that changes no file
- **THEN** the round is recorded as failed, and the next ask names the empty commit and the finding it left

### Requirement: `coding-loop/FR-12415` - a gate stamp is judged by the roles it was written from

The stamp check of `coding-loop/FR-2134` SHALL count a stamp as holding the pin when nothing under a package's `priv/ansible`
directory and nothing in `services.env` differs between the stamp's commit and the pin. A stamp whose commit the Lagrange
checkout does not know SHALL stay a finding.

#### Scenario: a landing that changed no role {#coding-loop/FR-12415/S1}
- **GIVEN** a pin taken 90 minutes ago whose commit differs from its parent in no role, and a stamp at that parent
- **WHEN** the health pass runs
- **THEN** it finds no `delivery:stamp:` finding, and finds one when the stamp is older than the last commit that changed a role

#### Scenario: an unknown stamp {#coding-loop/FR-12415/S2}
- **GIVEN** a pin taken 90 minutes ago and a stamp naming a commit the checkout lacks
- **WHEN** the health pass runs
- **THEN** it finds `delivery:stamp:HOST`

### Requirement: `coding-loop/FR-2051` - the orchestrator is the operator's window and needs no tool

Each product SHALL have one orchestrator through which its operator sets work and which manages the product's autonomous loop. The orchestrator's cycle, the digest (`coding-loop/FR-2041`), the drift check (`coding-loop/FR-2054`) and the fleet read (`coding-loop/FR-2055`) SHALL run the same when the operator has no tool configured. A message from an operator's tool SHALL name the tool and the operator it acts for. The orchestrator SHALL act on it only where that operator's standing grants cover it, and SHALL put anything else to the operator in the next batch with the tool's recommendation. A tool SHALL NOT grant, SHALL NOT loosen a guard, and SHALL NOT act on an item of the grants' not-granted list.

#### Scenario: no tool configured {#coding-loop/FR-2051/S1}
- **GIVEN** an operator with no tool and a product with runnable changes
- **WHEN** a window closes
- **THEN** the `vitals` entry, the drift figures and the digest are written as for an operator with a tool, and no item asks for a tool

#### Scenario: a tool asks for what no grant covers {#coding-loop/FR-2051/S2}
- **GIVEN** a direction from the operator's strategist to deploy to production
- **WHEN** the orchestrator reads it
- **THEN** the orchestrator refuses it with the reason "no grant", the operator's next batch holds it with the strategist's recommendation, and nothing is deployed

### Requirement: `coding-loop/FR-2052` - a strategy record per operator

`mix lagrange.loop strategy set|show [--operator NAME]` SHALL keep a `strategy` ledger entry per operator holding the goals (each with metric, target and date), the priority order of the operator's products and streams, and the current bets (each with its expected effect and a kill criterion). The entry SHALL be written by the operator through the orchestrator or by the operator's tool, SHALL name its author, and each revision SHALL cite the figures it read. Two operators' strategies SHALL be kept apart; when their priorities conflict on one product, the conflict SHALL go to that product's owner as one question.

#### Scenario: the operator sets a goal through the orchestrator {#coding-loop/FR-2052/S1}
- **GIVEN** an operator message "green base within 2 hours of each landing by 12-15"
- **WHEN** the orchestrator records it
- **THEN** a `strategy` revision by the operator holds that goal with its metric, target and date, and `strategy show` prints it

#### Scenario: two operators disagree on one product {#coding-loop/FR-2052/S2}
- **GIVEN** two operators whose strategies put different streams of one product first
- **WHEN** the second revision is written
- **THEN** both revisions are kept, and the product owner's next batch holds one question naming both priorities

### Requirement: `coding-loop/FR-2053` - a strategic task is a direction with a done criterion

A direction SHALL be an inbox item of kind `direction` from an operator or the operator's tool to one orchestrator, holding a decision, one line of reason, a done criterion, the evidence to return and the metric it expects to move. The orchestrator SHALL close it with that evidence, or refuse it with a reason. A direction open for a window with no answer SHALL raise a health item naming the direction and its addressee.

#### Scenario: an unanswered direction {#coding-loop/FR-2053/S1}
- **GIVEN** a direction to the RESHER orchestrator opened 70 minutes ago with no answer
- **WHEN** the health pass runs
- **THEN** a health item names the direction and its addressee

#### Scenario: a direction closed with evidence {#coding-loop/FR-2053/S2}
- **GIVEN** a direction "split prepush into parallel lanes, done when the median prepush is under 40 minutes"
- **WHEN** the orchestrator closes it
- **THEN** the closing entry holds the median it read and the runs it read it from

### Requirement: `coding-loop/FR-2054` - the loop checks the work against the strategy

The watch SHALL, once per window and with no model call, record for each product: the share of started and runnable changes linked to no goal of the operator's strategy, the goals whose metric moved away from its target over the window, and the plan items past due. The digest SHALL show these figures. When the unlinked share passes a third, or a goal is off target for two windows, the watch SHALL open one orchestrator item `drift: FIGURE, GOAL`. The orchestrator SHALL answer it in this order and stop at the first step that holds: correct its own plan; then, when the item stays open for another window, put a question to the operator. It SHALL hold drifting work only when a standing grant of the operator allows a hold.

#### Scenario: work drifts from the goals {#coding-loop/FR-2054/S1}
- **GIVEN** 6 started or runnable changes, 3 of them linked to no goal
- **WHEN** the window closes
- **THEN** the digest shows an unlinked share of one half, and one `drift` item names that figure

#### Scenario: drift with no correction reaches the operator {#coding-loop/FR-2054/S2}
- **GIVEN** a `drift` item open for two windows after the orchestrator rewrote its plan
- **WHEN** the next window closes
- **THEN** the operator's next batch holds a question naming the goal and the figure, and no work is held without a grant

### Requirement: `coding-loop/FR-2055` - one read of an operator's products

`mix lagrange.loop fleet [--operator NAME] [--json]` SHALL return one row per product of the operator on each loop host of the fleet file (`deployment/FR-478`). Each row SHALL hold the product's digest, its forecast (`coding-loop/FR-934`), its open health items, its drift figures, its last waste and weekly figures, and the operator's open decisions. A host that does not answer SHALL give a row naming the host and the error, and the read SHALL still exit 0 with every other row.

#### Scenario: one host is down {#coding-loop/FR-2055/S1}
- **GIVEN** a fleet file with two loop hosts serving four products, one host unreachable
- **WHEN** `fleet --json` runs
- **THEN** it exits 0 with full rows for the reachable host's products and one row per product of the other host naming it unreachable

### Requirement: `coding-loop/FR-2056` - directions and bets are scored

Each direction and each strategy bet SHALL record its predicted effect on a named metric. The weekly report SHALL show, per author (an operator or a named tool), the share of predictions whose effect held and the directions the operator reverted.

#### Scenario: a week of predictions {#coding-loop/FR-2056/S1}
- **GIVEN** a week with 10 directions by the operator's strategist, 6 of whose predicted effects held, and one the operator reverted
- **WHEN** the weekly report runs
- **THEN** the strategist's row shows a hit rate of 60% and one reverted direction

### Requirement: `coding-loop/FR-12441` - the steward starts a killed lane again

For each lane of its repository that the health probe lists as failed and whose line `Lagrange.Loop.Crashes.unit_class/2` calls a kill (a result `oom-kill` or `signal`), the steward's lane pass SHALL start the lane again by `NAME.launch` when the report's last marker is none or `NAME-RELAUNCHED`. It SHALL first end the report with `NAME-RELAUNCHED killed TIME`, so one kill starts a lane once, and SHALL add a pass to `NAME.task` that sends the lane on in the worktree it had, which it SHALL leave as it is. One pass SHALL start at most four lanes. A lane started again twice in the six hours before a kill, or whose start fails, SHALL open one orchestrator item `lane_killed:NAME` and end its report `NAME-FAILED-SEEN`. A start after a kill SHALL NOT count as the merge pass of a conflict.

#### Scenario: a killed lane is started once per kill {#coding-loop/FR-12441/S1}
- **GIVEN** a lane whose unit the OOM killer ended and whose report holds no marker
- **WHEN** the steward passes twice
- **THEN** the lane is started once, its worktree keeps its uncommitted work, and a later kill starts it once more

#### Scenario: a lane that keeps being killed goes to the orchestrator {#coding-loop/FR-12441/S2}
- **GIVEN** a lane started again twice in six hours
- **WHEN** it is killed a third time
- **THEN** it is not started, one item names it, and the next pass says nothing more

#### Scenario: a lane that ended is left alone {#coding-loop/FR-12441/S3}
- **GIVEN** a killed lane whose report ends in `READY`, `DONE` or `FAILED`, one that failed by its own exit code, and one of another repository
- **WHEN** the steward passes
- **THEN** none is started

### Requirement: `coding-loop/FR-12414` - the ticked tasks of a lane that still works are offered for landing

On a host with lane reports, each act pass of the steward SHALL offer for landing the tip of every `lane/NAME` branch that is checked out in a worktree of the repository, has a report without an ending line, got its last commit within `claim_lapse_hours` and ticks a task that is open on `origin/main`. It SHALL ship the commit by its id, SHALL read the commit and never the lane's work tree, and SHALL leave the branch, the worktree and the report of the lane unchanged. It SHALL offer one tip once, whatever the outcome, and SHALL neither relaunch the lane nor open an item for it. The steward SHALL look for lane branches in its own checkout and in every checkout the loops of the repository run in, and SHALL take from there the commit of a lane `origin` does not hold, of a working lane and of a finished one.

#### Scenario: a working lane's ticked commit lands and the lane works on {#coding-loop/FR-12414/S1}
- **GIVEN** a working lane whose tip ticks a task and whose work tree holds a file that is not committed
- **WHEN** the steward passes twice
- **THEN** the tip is shipped once by its commit id, and the branch, the file and the report are unchanged

#### Scenario: a refused tip waits for the lane's next commit {#coding-loop/FR-12414/S2}
- **GIVEN** a working lane whose tip conflicts with `main`
- **WHEN** the steward passes twice, and once more after the lane's next commit
- **THEN** the first tip is offered once and the next tip once, with no relaunch, no item and no line in the report

#### Scenario: nothing finished is not offered {#coding-loop/FR-12414/S3}
- **GIVEN** a working lane without a newly ticked task, a lane whose report ended, and a branch no worktree holds
- **WHEN** the steward passes
- **THEN** nothing is shipped

#### Scenario: a lane is found in the checkout of the loops {#coding-loop/FR-12414/S4}
- **GIVEN** a steward in a clone of its own, and a lane whose branch only the checkout of the loops holds
- **WHEN** the steward passes while the lane works, and again once its report ends with a `DONE` line
- **THEN** each pass ships the lane's commit by its id

### Requirement: `coding-loop/FR-12461` - the steward says why lanes did not land

After each landing the steward's hand-back landing (`coding-loop/FR-12438`) SHALL write the time, the lanes, the exit
status and the output of the landing to `last-landing-REPO.log` in the lane reports directory, REPO the name of the
steward's checkout, readable by every account and holding at most the last 256 KB of the output. A lane left for the
next pass SHALL be noted beside it with the time it was first left for later, until it lands, is refused or is gone.
Once a lane has waited so for over an hour, the pass SHALL open one orchestrator item `lane_land_later` that names the lanes, how long the first has waited, the last lines of the
output and the log's path; the item SHALL be closed once no lane waits over the hour.

#### Scenario: the output stays readable {#coding-loop/FR-12461/S1}
- **GIVEN** a done lane whose landing prints a long red and exits 1
- **WHEN** the steward's pass ends
- **THEN** `last-landing-REPO.log` holds the lane, the exit status and the end of the output in at most 256 KB, and the item of the refusal names the file

#### Scenario: a lane left for later for over an hour is asked about once {#coding-loop/FR-12461/S2}
- **GIVEN** a done lane the host has had no room for
- **WHEN** a pass leaves it for later, another does so over an hour later, and a third lands it
- **THEN** the first opens nothing, the second opens `lane_land_later` naming the lane and the log, and the third closes it

### Requirement: `coding-loop/FR-12462` - a task that opens with a person tag is a person's

A task whose text starts with `[person]` or `[человек]`, in any case and after any leading `(...)` note or `{key: value}`
marker, SHALL be a person's: the loop's plan SHALL skip it as attended before a coder starts, and the person queue SHALL
list it as it lists an `(attended)` task. The tag anywhere else in the text SHALL change nothing.

#### Scenario: the plan skips a tagged task {#coding-loop/FR-12462/S1}
- **GIVEN** a change with the open tasks `1.1 Build it`, `1.2 [человек] Put the key in place`, `1.3 (from 109 6.1) {person: owner} [Person] Agree` and `1.4 Print [person] in the header`
- **WHEN** the loop picks its tasks
- **THEN** it takes 1.1 and 1.4 and skips 1.2 and 1.3 as attended

#### Scenario: the person queue lists it {#coding-loop/FR-12462/S2}
- **GIVEN** an approved change with the open task `1.2 [человек] Put the key in place`
- **WHEN** the person queue is read
- **THEN** it holds one item for the task

### Requirement: `coding-loop/FR-12463` - a seat has no more places than warm slots

The lanes of a seat (`coding-loop/FR-561`), whatever setting they come from, SHALL be at most the size of the warm-slot
pool of its host profile (`coding-loop/FR-447`), so its target and its idle places name only places a run can take. A
profile with no pool SHALL leave the lanes as they are.

#### Scenario: idle places stop at the pool {#coding-loop/FR-12463/S1}
- **GIVEN** a host profile with 40 lanes and 2 slots and no running loop
- **WHEN** the watch records its tick
- **THEN** the tick has 2 lanes and 2 idle places; with 0 slots it has 40

### Requirement: `coding-loop/FR-12438` - the steward lands lanes in one batch by the command the repository has

An act pass of the steward SHALL land the finished lanes and the offered tips of working lanes (`coding-loop/FR-12414`) by one command, at most four of them in one pass and the finished ones first. The command SHALL be `mix lagrange.ship` where the repository holds it, else `mix gatehouse.hotfix.land` with the remote `origin`, run in a worktree of its own that the pass removes, so the checkout of the steward stays as it is. The pass SHALL read from the output, for each lane, whether it landed, conflicted or was red, and SHALL treat a lane left out of a batch as refused while the others count as landed. WHEN the landing ends because another landing holds the repository or a check host has no room, the pass SHALL record nothing for the lanes it did not land, so the next pass offers them again. The mix of a loop host SHALL run both landing commands on the host itself, never on a check seat, whose clone cannot push.

#### Scenario: one landing takes the finished and the working lanes {#coding-loop/FR-12438/S1}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the steward passes and the landing reports the first as merged and landed and the second as conflicting
- **THEN** one landing was run for both, the finished lane's report ends with `LANDED` and the commit, and the working lane's tip is recorded as refused with the conflicting paths

#### Scenario: a busy host refuses no lane {#coding-loop/FR-12438/S2}
- **GIVEN** a finished lane and a working lane with a ticked task
- **WHEN** the landing ends because the host is busy, and the steward passes again
- **THEN** neither lane's report or offer changed after the first pass, no item was opened, and the second pass lands both

#### Scenario: a product lands by the platform's command {#coding-loop/FR-12438/S3}
- **GIVEN** a repository without `lagrange.ship`
- **WHEN** the steward lands two refs there
- **THEN** `mix gatehouse.hotfix.land --remote origin` runs once with both refs in a detached worktree at `origin/main`, which is gone afterwards, and the checkout of the steward is unchanged

#### Scenario: a landing runs on the loop host {#coding-loop/FR-12438/S4}
- **GIVEN** a loop host with a check seat
- **WHEN** `mix gatehouse.hotfix.land` or `mix lagrange.ship` is run there
- **THEN** the seat compiles the tree and the command runs on the host on that build

### Requirement: `coding-loop/FR-12440` - an old copy of a platform skill warns and refuses no run

The start check of the loop SHALL report a directory under `.claude/skills/` that differs from the pinned platform's skill of that name as a warning naming the skill, the command that refreshes it and the command that removes it, and SHALL NOT refuse a run for it. It SHALL refuse a run when no source provides `lagrange-lane-protocol` (`coding-loop/FR-144`).

#### Scenario: an old copy starts the run with a warning {#coding-loop/FR-12440/S1}
- **GIVEN** a product with a committed `lagrange-lane-protocol` that differs from the pinned copy
- **WHEN** the loop checks a start
- **THEN** the `protocol` check is a warning naming the skill and both commands, and the start has no reason to refuse

### Requirement: `coding-loop/FR-12423` - a stopped loop's parked run holds no task and no change

A run that `stop` or `pause --change` parked SHALL hold neither its task nor its change: the watch and a new run SHALL take the task again once no hold stands on the change and its claim is free, whether the change is approved or in progress. The run and its ask SHALL stay in `status` until a later run supersedes them.

#### Scenario: a lifted hold starts an approved change {#coding-loop/FR-12423/S1}
- **GIVEN** a loop on an approved change stopped with `--hold` and `--release`
- **WHEN** `resume --change` runs and the watch ticks
- **THEN** the watch starts the change from the stopped loop's branch

#### Scenario: a lifted hold starts a change in progress {#coding-loop/FR-12423/S2}
- **GIVEN** the same on a change in progress
- **WHEN** `resume --change` runs and the watch ticks
- **THEN** the watch starts the change

### Requirement: `coding-loop/FR-12464` - a red batch refuses only its culprit

When the landing of more than one lane (`coding-loop/FR-12438`) ends in a red that names none of its branches, and it
is neither a conflict nor left for later, the steward SHALL refuse none of the lanes it says so of. The next landing
that the host takes SHALL hold at most half as many lanes, rounded up, and so on until a red lane lands alone, which is
refused as a batch of one is. Once a landing is not narrowed again, the next one SHALL take the usual number of lanes.

#### Scenario: a shared red refuses only its culprit {#coding-loop/FR-12464/S1}
- **GIVEN** three done lanes, one of which turns any landing that holds it red without naming a branch
- **WHEN** the steward passes until every lane has ended
- **THEN** the other two are landed, the culprit alone is refused with one orchestrator item, and no item names the others

#### Scenario: a busy host keeps the batch narrow {#coding-loop/FR-12464/S2}
- **GIVEN** a batch of three that went red without naming a branch
- **WHEN** the next pass finds the host busy and the one after it lands
- **THEN** that landing holds two lanes

### Requirement: `coding-loop/FR-12421` - a check-in shows the seat queue

`mix lagrange.loop checkin` SHALL show, for the repository of each mirror of the host, the rows of `lagrange-lane-gate REPO queue` (`deployment/FR-12271`): the free seats, each holder and each waiting run with its refusal, all of them in the JSON. A host without the command or without seats of that repository SHALL have no such section. A command that fails SHALL be one row of `unread` with its exit and first line.

#### Scenario: a holder and a waiting run {#coding-loop/FR-12421/S1}
- **GIVEN** a seat held for two hours and a run that waits for memory
- **WHEN** a check-in runs
- **THEN** its section names both, the wait and the refusal, and the JSON holds both rows

#### Scenario: a queue that does not read {#coding-loop/FR-12421/S2}
- **GIVEN** a gate entry that fails, one that has no seats of the repository, and none
- **WHEN** a check-in runs with each
- **THEN** the first is one row of `unread` and the others add nothing

### Requirement: `coding-loop/FR-1954` - one agent session scheduler seats every headless session on a host

A loop host SHALL keep one agent session scheduler: a seat store under the
host profile's root that every headless agent CLI session on the host takes a
seat from before it starts and gives back when it ends, the seat naming its
workload (`loop`, `lane` or a foreign workload's name), its Unix user, its
unit and its working directory. Loop turns SHALL take seats through
`Lagrange.Loop.Accounts`; orchestrator lanes and other workloads SHALL take
them through the command `lagrange-agent-seat WORKLOAD -- claude ARGS`, which
a workload calls instead of `claude -p` and which runs the CLI unchanged once
seated. The scheduler SHALL reserve `loops_reserved` (default 0.10) of the
host's seats, and of the seats a CLI refusal frees, for loop turns, whatever
other workloads ask. When the agent CLI refuses a session, the scheduler SHALL
seat no new session of any workload until one probe is accepted, and SHALL
then give the first seats back to the loops. A workload that does not call the
wrapper is still seen by `coding-loop/FR-1955`; the scheduler SHALL never
stop, edit or throttle a running session of any workload.

#### Scenario: a foreign workload seats through the wrapper {#coding-loop/FR-1954/S1}
- **GIVEN** a host with 4 seats, `loops_reserved: 0.25`, and a foreign workload holding 3 seats through `lagrange-agent-seat stand -- claude -p`
- **WHEN** the foreign workload asks a fourth seat and a loop turn asks one
- **THEN** the foreign workload waits and the loop turn is seated

#### Scenario: after a refusal the loops are seated first {#coding-loop/FR-1954/S2}
- **GIVEN** a refusal that stopped new seats, a lane and a loop turn both waiting
- **WHEN** a probe is accepted
- **THEN** the loop turn takes the first freed seat and the lane the next

#### Scenario: the wrapper runs the CLI unchanged {#coding-loop/FR-1954/S3}
- **GIVEN** a fake CLI that echoes its arguments and its standard input
- **WHEN** `lagrange-agent-seat lane -- FAKE -p --model x` runs with a prompt on its standard input
- **THEN** the output holds the same arguments and prompt, the exit status is the CLI's, and the seat is free afterwards

### Requirement: `coding-loop/FR-1955` - the host usage watch names a foreign workload that takes over the agent sessions

The health pass (`coding-loop/FR-1616`) SHALL read the agent CLI session
records of every account home on the host that the loop's user may read
(`~/.claude/projects` and `~/.config/lagrange/claude/*/projects`), weigh each
assistant record's usage once per message id with the loop's weights
(`Lagrange.Loop.Weights`), sum the records of the last `window_s` (default two
hours) by working directory, and attribute each directory to a workload:
`loop` under a loop root, `lane` under a lane root, else a foreign workload
named by its directory and by the systemd unit of a running `claude` process
whose unit's working directory holds it. It SHALL find
`agent-share:<workload>` when a foreign workload's share of the window is at
least `foreign_share` (default 0.25), and `agent-share:loops` when the loops'
share is under `loops_reserved` (default 0.10) while other workloads used the
window; each finding names the workload, its unit or "no unit", its share,
its session count and the loops' share, and is an alert item of
`coding-loop/FR-1617`, resolved when its condition leaves. The `lagrange_host`
role SHALL grant the loop's user read access to those directories of each
account home it lists. The watch only reports: it SHALL never stop, edit or
throttle a foreign workload.

#### Scenario: a foreign workload over its share {#coding-loop/FR-1955/S1}
- **GIVEN** fixture homes where a directory owned by a fake unit used 64% of the last two hours, lanes 32% and loops 4%
- **WHEN** the watch reads them
- **THEN** it finds `agent-share:` for that directory naming the unit, 64%, its session count and the loops' 4%

#### Scenario: a foreign workload under its share {#coding-loop/FR-1955/S2}
- **GIVEN** a foreign directory with 10% of the window
- **WHEN** the watch reads it
- **THEN** it finds nothing for that directory

#### Scenario: the loops under their reserved share {#coding-loop/FR-1955/S3}
- **GIVEN** loops at 4% of a window lanes and a foreign workload used
- **WHEN** the watch reads it
- **THEN** it finds `agent-share:loops` naming the loops' share

#### Scenario: old records and repeated message ids {#coding-loop/FR-1955/S4}
- **GIVEN** records older than the window and an assistant message repeated once per content block
- **WHEN** the watch reads them
- **THEN** the old records count nothing and the repeated message counts once

### Requirement: `coding-loop/FR-2155` - a decided answer with no delivery is an alert

The health pass SHALL raise one orchestrator item `answer:undelivered:ROOT` when an open decided ask of ROOT has had no delivery started for over `undelivered_minutes` (default 15) since its decision. The item SHALL name the count, the oldest run and whether a watch ticks for ROOT: a fresh tick row with its waiting work's cause, a stale one with its last tick time, or none. It SHALL resolve when no such answer is left.

#### Scenario: a repository with no watch {#coding-loop/FR-2155/S1}
- **GIVEN** a root with two asks decided 20 minutes ago, no `delivery_started` event and no tick row
- **WHEN** the health pass runs
- **THEN** one item `answer:undelivered:ROOT` names 2 answers, the oldest run and "no watch has ticked for ROOT"

#### Scenario: a ticking watch names its cause {#coding-loop/FR-2155/S2}
- **GIVEN** a root with an ask decided 20 minutes ago and a fresh tick row whose work's cause is `limit_wait`
- **WHEN** the health pass runs
- **THEN** the item says a watch ticks for ROOT and names `limit_wait`

#### Scenario: a started delivery resolves it {#coding-loop/FR-2155/S3}
- **GIVEN** the item of S1 and a `delivery_started` event for each run after it
- **WHEN** the health pass runs again
- **THEN** the item resolves

### Requirement: `coding-loop/FR-2156` - a slow watch tick is an alert that names its hottest frame

The watch SHALL keep the length and hot frames of its last `slow_ticks` (default 3) ticks in its tick row. The health pass SHALL raise one orchestrator item `watch:slow:ROOT` when each of those ticks took over `tick_budget_seconds` (default 30), naming their lengths and the frame with the highest share, and SHALL resolve it after a tick under the budget. The `watch:ROOT` finding SHALL name the last tick's length and hottest frame when the row holds them.

#### Scenario: three slow ticks name the withdraw frame {#coding-loop/FR-2156/S1}
- **GIVEN** a tick row whose last three ticks took 58, 61 and 62 s with hot frame `Lagrange.Loop.Inbox.withdraw/3` at 73%
- **WHEN** the health pass runs
- **THEN** one item `watch:slow:ROOT` names the three lengths and `Lagrange.Loop.Inbox.withdraw/3=73%`

#### Scenario: one slow tick is no alert {#coding-loop/FR-2156/S2}
- **GIVEN** a tick row whose last ticks took 62, 4 and 5 s
- **WHEN** the health pass runs
- **THEN** no `watch:slow:ROOT` item is open

#### Scenario: a stale watch names its last tick {#coding-loop/FR-2156/S3}
- **GIVEN** a tick row last written 40 minutes ago whose last tick took 2087889 ms with hot frame `Lagrange.Loop.Inbox.withdraw/3` at 93%
- **WHEN** the health pass runs
- **THEN** the `watch:ROOT` item names 2087889 ms and `Lagrange.Loop.Inbox.withdraw/3=93%`

### Requirement: `coding-loop/FR-1644` - a heal on a host whose landings do not push asks once instead of rebuilding

When the loop settings do not set `push: true`, the watch SHALL NOT rebuild a diverged base that `coding-loop/FR-881` would heal. It SHALL keep the base and open one item `heal_unpushed:BASE` for the person that names the setting `loop: [push:]` and each local-only commit, SHALL NOT open it again while it is open, and SHALL close it when the base no longer diverges or `push: true` is set.

#### Scenario: a host without push keeps the base and asks once {#coding-loop/FR-1644/S1}
- **GIVEN** a loop checkout whose settings have no `push:`, and a local main one runner commit ahead of a moved upstream
- **WHEN** the watch ticks twice
- **THEN** the base is unchanged, no `heal/*` branch, `refs/loop/diverged/*` ref or queue entry exists, and exactly one open item `heal_unpushed:main` names `push:` and the commit

#### Scenario: a host with push heals as before {#coding-loop/FR-1644/S2}
- **GIVEN** the same checkout with `push: true`
- **WHEN** the watch ticks
- **THEN** the base is healed as `coding-loop/FR-881` says and no `heal_unpushed:` item is open

### Requirement: `coding-loop/FR-1645` - the runner's commits carry a run trailer and the heal requires it

Every commit the runner makes with `Git.runner_env/0` SHALL carry the trailer `Loop-Run: RUN_ID`. The heal SHALL count a local-only non-merge commit as the runner's only when it carries that trailer as well as meeting `coding-loop/FR-881`'s tests. Every commit the watch makes itself outside a run (the pin bump and any other) SHALL carry `Loop-Run: watch`, and the heal SHALL count such a commit as the runner's without a `Change:` trailer.

#### Scenario: a person commit as the runner's git user is not healed {#coding-loop/FR-1645/S1}
- **GIVEN** a local main ahead of a moved upstream by one commit with the checkout's `user.email`, a `Change:` trailer and no `Loop-Run:` trailer
- **WHEN** the watch ticks with `push: true`
- **THEN** the base is kept and the person's `diverged:main` item names the commit

#### Scenario: a task commit carries the run trailer {#coding-loop/FR-1645/S2}
- **GIVEN** a run with id R that closes a task
- **WHEN** the runner commits the task
- **THEN** the commit's trailers hold `Loop-Run: R`

#### Scenario: a watch commit is the runner's own {#coding-loop/FR-1645/S3}
- **GIVEN** a local main ahead of a moved upstream by a task commit with `Loop-Run: R` and a pin bump the watch committed, which carries `Loop-Run: watch` and no `Change:`
- **WHEN** the watch ticks with `push: true`
- **THEN** the base is healed onto the upstream and no `diverged:main` item is open

### Requirement: `coding-loop/FR-803` - a gate stopped at its wall time is judged by its stop

When a check's output carries the lane gate's line `ran over its wall time of S s; stopped`, or the check exits 124, `Gate.parse/2` SHALL end it `environment: :wall_time`, before it reads step lines, a summary line or a compile failure. Its findings SHALL be one finding `tests` with the last `Failed:` or `N failures` line printed before the stop, or `no test result before the stop` when there is none, and its tail SHALL end at that line. The runner SHALL NOT rerun a `:wall_time` check unchanged on any seat; it SHALL park the run with kind `wall_time` and an ask that names the wall in seconds, the `Finished in` time printed, the route's prediction from the log's first line and the failed count.

#### Scenario: a seat run stopped after its result {#coding-loop/FR-803/S1}
- **GIVEN** an output whose first line routes to `check-178` at `219 s`, that prints `Finished in 3424.9 seconds`, `Failed: 1 property, 65 tests`, then `ExUnit.Server` ETS errors, and ends `lane-gate: seat 1 of resher ran over its wall time of 3600 s; stopped`, with status 124
- **WHEN** it is parsed and the runner parks the run
- **THEN** the environment is `:wall_time`, the finding reads `Failed: 1 property, 65 tests`, the ask names `3600 s`, `3424.9`, `219 s` and `65`, and neither the tail nor the ask holds `ExUnit.Server`

#### Scenario: the stop line decides with another status {#coding-loop/FR-803/S2}
- **GIVEN** an output that ends with the stop line and exits 1
- **WHEN** it is parsed
- **THEN** the environment is `:wall_time`

#### Scenario: a stop with no test result {#coding-loop/FR-803/S3}
- **GIVEN** an output that exits 124 and printed no test result line
- **WHEN** it is parsed
- **THEN** the environment is `:wall_time` and the finding reads `no test result before the stop`

#### Scenario: no rerun of a stopped seat run {#coding-loop/FR-803/S4}
- **GIVEN** a seat check that prints a seat start line and the stop line
- **WHEN** the runner judges the turn
- **THEN** it runs no second check and the run parks with kind `wall_time`

### Requirement: `coding-loop/FR-1646` - a runner gate whose steps change a tracked file is red and names the file

The runner SHALL take the worktree's tree before a task gate starts and after it ends. When the two differ, the check SHALL be red with the finding `gate changed tracked files:` followed by the changed paths, its verdict SHALL NOT be reused for the task commit, and the check's tree SHALL be the tree taken before the gate.

#### Scenario: a step that formats a file turns the check red {#coding-loop/FR-1646/S1}
- **GIVEN** a run whose stub gate passes and rewrites the tracked file `lib/a.ex` while it runs
- **WHEN** the runner gates the turn
- **THEN** the check is red, its finding names `lib/a.ex`, and no task commit is made

#### Scenario: a gate that writes only ignored files is judged as before {#coding-loop/FR-1646/S2}
- **GIVEN** a stub gate that passes and writes only `_build/x`, an ignored path
- **WHEN** the runner gates the turn
- **THEN** the check is green and its tree is the tree from before the gate

### Requirement: `coding-loop/FR-1633` - the package seed is measured, bounded in bytes and names what it left out

The watch SHALL run each package's `mix deps.compile` of a seed build under `nice -n 19` and SHALL record one `prepared` event (`coding-loop/FR-451`) with `source` `seed_build`, the build's `wall_ms` and `cpu_ms` and the number of packages built. The seed's `COMPLETE` SHALL name the seed's total bytes. After building, the prune SHALL also drop the oldest keys not live while the bytes of all seeds exceed the pool's byte bound, and SHALL NOT drop a live key or the newest key. A package whose `mix deps.compile` fails SHALL be named in the seed's `COMPLETE` and in one line of the watch log, and the seed SHALL stay whole.

#### Scenario: the seed build is recorded {#coding-loop/FR-1633/S1}
- **GIVEN** a base with two packages and a watch tick that builds the seed of its new key with a stub `mix`
- **WHEN** the seed is built
- **THEN** each package's `mix deps.compile` ran under `nice -n 19` and one `prepared` event with `source` `seed_build`, a `wall_ms`, a `cpu_ms` and `packages` 2 is stored

#### Scenario: the byte bound drops the oldest key {#coding-loop/FR-1633/S2}
- **GIVEN** three whole seeds of 40 MB each, one of them live, and a byte bound of 100 MB
- **WHEN** the prune runs
- **THEN** the oldest seed that is not live is dropped, the live seed and the newest seed stay, and a bound below the newest seed's size drops no key

#### Scenario: a failed package is named {#coding-loop/FR-1633/S3}
- **GIVEN** a stub `mix` whose `deps.compile` fails in `packages/bad`
- **WHEN** the seed is built
- **THEN** `COMPLETE` names `packages/bad` as failed, the watch log holds one line naming it, the seed is still whole and the other package's build is in it

| Item | Baseline | Target |
|---|---|---|
| Seed builds with a recorded wall and CPU time (2026-11-28) | 0 | every build |
| Failed package builds named | 0 | every one |

### Requirement: `coding-loop/FR-12422` - an hour of CPU time the provider takes is one alert

Each health pass SHALL keep a reading of the host's stolen CPU ticks. When over `steal_percent` (15) of the ticks of the last `steal_minutes` (60) were stolen, the pass SHALL find `steal:HOST`, one alert, which says that the load is the provider's and not ours, gives the percent of that time and of the last ten minutes, and names each clock hour (UTC) of the last day over the bound with its percent. With readings of a shorter time it SHALL find nothing.

#### Scenario: a bad hour {#coding-loop/FR-12422/S1}
- **GIVEN** passes every ten minutes, 10% stolen for an hour and 23% for the next
- **WHEN** the last pass runs
- **THEN** one alert names the provider, 23.0% and the hour over the bound, and not the hour under it

#### Scenario: less, or not for an hour {#coding-loop/FR-12422/S2}
- **GIVEN** 23% stolen for 50 minutes, or for ten minutes after 12%
- **WHEN** the last pass runs
- **THEN** it finds nothing

### Requirement: `coding-loop/FR-12419` - a machine state is one item per repository and cause

The watch SHALL keep one open `wait` item per repository and cause for the changes that wait on a machine state (a slot
of one pool, a claim a running loop holds, a usage limit of one account). Its text SHALL hold the cause and the count of
changes, and its data the list of them. A change that joins or leaves the cause SHALL revise that item and open none.
`mix lagrange.loop status` SHALL list the cause on one line under `Waiting:`, with the count.

#### Scenario: many changes wait on one pool {#coding-loop/FR-12419/S1}
- **GIVEN** 40 approved changes that wait on a slot of one pool and 2 that wait on a claim of one running loop
- **WHEN** the watch ticks twice, one of the 40 having started between the ticks
- **THEN** the repository has two open `wait` items, the first with the count 39 and the 39 names

### Requirement: `coding-loop/FR-12431` - an item whose condition is over closes at the next tick

At each tick the watch SHALL close, in one update per class and with `closed_as` `cleared`, every undecided item whose
condition is over, whoever it is addressed to: a refusal by a usage limit whose reset time passed, a `raised` item no
run waits on, an alert on a unit or scope the host no longer has, and an ask whose run ended or is gone, whatever
checkout or host it was raised in. The failed `session-N.scope` units of one scope SHALL be one family and one alert.
A `failed`, `harness:delivery:` or `harness:finish:` item SHALL close when its change had a run that started, an answer
or a landing after the item was last raised, or is archived. The notice that an ask was closed
with its ended run SHALL close when the change had such a run, answer or landing after the ask was raised, when the
change is archived, or when the reset time of the usage limit the ask names passed. A `lane_land`, `lane_failed`,
`lane_cut` or `handback` item SHALL NOT close by this rule. An item somebody decided SHALL stay as it is.

#### Scenario: a limit that reset {#coding-loop/FR-12431/S1}
- **GIVEN** a `raised` item for the person on a limit refusal whose reset time passed, one whose reset is in an hour, and one the person decided
- **WHEN** the watch ticks
- **THEN** only the first closes, as `cleared`

#### Scenario: a scope and a checkout that are gone {#coding-loop/FR-12431/S2}
- **GIVEN** an alert on the failed `session-12.scope`, one on the `session` family the host still lists, and an ask item of a checkout this host lacks whose run is abandoned
- **WHEN** the watch ticks
- **THEN** the alert on the one session and the ask item are closed, and the family alert stays

#### Scenario: a failure and a harness alert end with their change {#coding-loop/FR-12431/S3}
- **GIVEN** a `failed`, a `harness:delivery:` and a `harness:finish:` item of each of two changes and a `lane_failed` item of the first
- **WHEN** the first change is run again and the inbox is cleared
- **THEN** its three items close, while the `lane_failed` item, the other change's items and an item raised after the run stay

#### Scenario: the notice of a closed ask {#coding-loop/FR-12431/S4}
- **GIVEN** notices that the asks of six ended runs were closed: the change of one was run again after the ask, of one answered, of one archived, one ask names a limit that reset and one a limit that did not, and the last change did not move on
- **WHEN** the inbox is cleared
- **THEN** the first four notices close, as `cleared`, and the last two stay

### Requirement: `coding-loop/FR-12432` - one command settles a class of items

`mix lagrange.loop decide --match KIND[,KEY-GLOB] ANSWER --dry-run|--apply` SHALL settle every open undecided item of the
repository whose kind is KIND and whose key matches KEY-GLOB; `*` SHALL match every kind. With `--dry-run` it SHALL
change nothing and print the count per kind and addressee and three examples. With `--apply` it SHALL record ANSWER and
who decided on each item, in one update, and print the count. It SHALL refuse a call with neither switch, and SHALL
leave the asks of waiting runs, printing how many it left. An item decided between the two calls SHALL keep its first
decision (`coding-loop/FR-206`). An `--apply` by the orchestrator SHALL leave the person's items and print their count.

#### Scenario: a dry run, then the act {#coding-loop/FR-12432/S1}
- **GIVEN** 100 open `alert` items keyed `health:unit:dev1:session-N.scope`, 5 other alerts and one waiting run's ask
- **WHEN** `decide --match 'alert,health:unit:*' close --dry-run` runs, then the same with `--apply`
- **THEN** the first prints 100 and three examples and closes nothing, and the second closes the 100 with one decision each and leaves the 5 alerts and the ask

#### Scenario: the person's items stay the person's {#coding-loop/FR-12432/S2}
- **GIVEN** two open `raised` items, one for the person and one for the orchestrator
- **WHEN** `decide --match raised close --apply --by orchestrator` runs
- **THEN** only the orchestrator's item closes and the output says one item of the person was left

### Requirement: `coding-loop/FR-12494` - a host turns its loops to the tasks' own tests

A host profile SHALL accept `task_gate: :async` or `task_gate: :end` and refuse another value by the key's name. With `task_gate: :end` in the profile, a loop of the host whose repository keeps the default `task_gate:` SHALL run in the mode `:end` (`coding-loop/FR-2145`); the finish gate and a mode the repository names stay as they are. The `loop_host` role SHALL write the row's `task_gate` into the profile and leave the key out for a row without it.

#### Scenario: the profile's mode stands over the default {#coding-loop/FR-12494/S1}
- **GIVEN** a repository without a `task_gate:` and a host profile with `task_gate: :end`
- **WHEN** a loop reads its settings
- **THEN** its task gate is `:end` and its finish gate is unchanged

#### Scenario: the repository's mode wins {#coding-loop/FR-12494/S2}
- **GIVEN** a repository with `task_gate: :sync` and a host profile with `task_gate: :end`
- **WHEN** a loop reads its settings
- **THEN** its task gate is `:sync`

#### Scenario: another value is refused {#coding-loop/FR-12494/S3}
- **GIVEN** a host profile with `task_gate: :never`
- **WHEN** the profile loads
- **THEN** it is refused with the key's name

#### Scenario: the inventory row reaches the profile {#coding-loop/FR-12494/S4}
- **GIVEN** a loop account's inventory row with `task_gate: end`
- **WHEN** the role writes the host profile
- **THEN** the profile holds `task_gate: :end`, and a row without the key leaves it out

### Requirement: `coding-loop/FR-12495` - a task without a command runs its own test files

Under `task_gate: :end` a task whose Verify text holds no `mix test` command SHALL be checked by one `mix lagrange.focus` run of the test files its text names in front of its records and the test files its turn changed, those that exist. A red run SHALL block the task's commit with the command and the tail of its output. A run without a verdict, for want of a seat (exit 75) or a focused run past its ten minutes, SHALL block no task and be logged: the finish gate judges the head.

#### Scenario: named and changed test files run {#coding-loop/FR-12495/S1}
- **GIVEN** a task that names one existing and one missing test file and a turn that added a third
- **WHEN** the task is checked
- **THEN** one focused run holds the existing and the added file

#### Scenario: red blocks, no verdict does not {#coding-loop/FR-12495/S2}
- **GIVEN** a task that names a test file
- **WHEN** its run ends red, and again for want of a seat
- **THEN** the red one blocks the commit with its output and the other does not

#### Scenario: a Verify command stands on its own {#coding-loop/FR-12495/S3}
- **GIVEN** a task with a `mix test` command after Verify that names another test file beside it
- **WHEN** the task is checked
- **THEN** only the command runs

### Requirement: `coding-loop/FR-12498` - a busy loop command runs on a build of its own dependencies

When no seat compiles the build of a `mix lagrange.loop` command, `lagrange-mix` SHALL run it on the newest cached build
of the repository whose dependencies are those of the checkout's `mix.lock`, and on no other. With no such build the
command SHALL wait for a seat, and its message SHALL name the dependencies it found no build of. A command that never
waits for a seat (`coding-loop/FR-2170`: the read-only ones, `mix help` and the prunes of this machine) SHALL run on such a
build too, a read-only loop command first on the checkout's own `_build` when its stamps name the checkout's HEAD and
`mix.lock`; with neither it SHALL run on the newest cached build of any tree and say so on stderr. The cache SHALL keep
the newest build on main's `mix.lock` beside its four newest builds, at most one build more.

#### Scenario: a build of other dependencies is not taken {#coding-loop/FR-12498/S1}
- **GIVEN** every seat busy and a cached build of the repository on another `mix.lock`
- **WHEN** `mix lagrange.loop gc` runs with no wait allowed
- **THEN** it exits 75, names the dependencies of the checkout's `mix.lock`, and nothing ran on that build

#### Scenario: the newest build of the same dependencies is taken {#coding-loop/FR-12498/S2}
- **GIVEN** every seat busy, a newer cached build on another `mix.lock` and two older ones on the checkout's
- **WHEN** `mix lagrange.loop gc` runs
- **THEN** it runs on the newer of the two

#### Scenario: a read-only command answers at once {#coding-loop/FR-12498/S3}
- **GIVEN** every seat busy and a cached build on another `mix.lock`
- **WHEN** `mix lagrange.loop status` runs, then again with a cached build on the checkout's `mix.lock`, then again with a fresh `_build`
- **THEN** the first runs on the other build with a line on stderr, the second on the fitting build and the third on the checkout's own, both silent, and no seat is asked

#### Scenario: the build of main outlives newer ones {#coding-loop/FR-12498/S4}
- **GIVEN** two old cached builds on main's `mix.lock` and four newer ones of other trees
- **WHEN** a seat sends a build of a fifth tree
- **THEN** the cache holds its four newest builds and the newer of the two on main's `mix.lock`

### Requirement: `coding-loop/FR-12496` - a change is parked only when its own work failed

The watch SHALL park a change for a person or the orchestrator only when the
change's own work failed: a crash of class `change` whose error is not the
host's, a `stalled` or `refused` verdict, or a run withdrawn for a reason that
is not the platform's. A loop that a hold, a dependency, a moved base, a task
done or gone on the base, a newer loop, a run past its wait, a dead delivery, a
duplicate start or the host ended SHALL count as `transient` when no such
failure stands beside it: the watch starts the change again once the cause is
gone, within `health: [failed_retries:]` and the ceiling of `coding-loop/FR-570`,
and files no item before those are used. The reading SHALL hold for loops that
ended before it: an open item it no longer justifies closes at the next tick.
A failed loop whose events name no cause SHALL start again at most once; when
the next one ends with no cause too, one orchestrator item SHALL call it a
platform fault and name the loop and the missing record. One tick SHALL start at
most the free turns of the machine's limit, however many changes are due. Every
path that ends a loop `failed` SHALL record its reason, and the daily prune SHALL
keep that record until a later loop of the change converges.

#### Scenario: a loop the platform ended starts again {#coding-loop/FR-12496/S1}
- **GIVEN** change `c` with an open item `failed:c:merits`, whose loop failed only by a run withdrawn as "retried on a moved base", "done on main at SHA", "held by its dependency x, which has not landed" or "its loop was superseded by loop N", or by a crash on "permission denied" or "git reset timed out"
- **WHEN** the watch ticks
- **THEN** the item closes and none opens, and `c` starts at once after a withdrawal, after the backoff after a crash of the host, and when `x` landed after the hold on `x`

#### Scenario: a failure of the change's own work asks once {#coding-loop/FR-12496/S2}
- **GIVEN** change `c` whose loop holds a crash in its own code, a verdict `stalled` or `refused`, or a run withdrawn as "settled: the task cannot be built as written", beside a run withdrawn as "done on main at SHA"
- **WHEN** the watch ticks twice
- **THEN** `c` is not started and one item `failed:c:merits` stands

#### Scenario: no recorded cause is a platform fault after one start {#coding-loop/FR-12496/S3}
- **GIVEN** change `c` whose loop failed with no event that names a cause
- **WHEN** the watch ticks 11 minutes later, and the loop it starts fails with no cause too
- **THEN** `c` started once, and one orchestrator item `failed:c:unrecorded` names the second loop and the missing record and recommends no edit of `c`

#### Scenario: many due changes start no storm {#coding-loop/FR-12496/S4}
- **GIVEN** five changes the platform ended, all due, and a limit of 2 turns with none in use
- **WHEN** the watch ticks
- **THEN** it starts 2 and the other 3 wait on the limit; a change the platform ended three times in a row with `failed_retries` 2 is not started and has one orchestrator item

#### Scenario: the cause outlives the prune {#coding-loop/FR-12496/S5}
- **GIVEN** a failed loop of `c` with a withdrawal and a turn event, both 20 days old
- **WHEN** the daily prune runs, then a later loop of `c` converges and the prune runs the next day
- **THEN** the first prune removes the turn alone and the second removes the withdrawal

### Requirement: `coding-loop/FR-12499` - a landing that holds the lock asks for a landing's seat

Every mix run a loop's landing starts while it holds the land lock SHALL carry `LAGRANGE_MIX_CLASS=land`, unless the run's environment already sets that variable, and no run after the landing SHALL carry it.

#### Scenario: the gate of a landing {#coding-loop/FR-12499/S1}
- **GIVEN** a branch queued by its run and no seat class in the environment
- **WHEN** the run lands it through the queue
- **THEN** its gate sees the seat class `land`, and the class is unset after the landing

### Requirement: `coding-loop/FR-12291` - a run ended by memory pressure is the machine's fault

The watch SHALL class a loop unit whose journal tail holds "Failed with result 'oom-kill'" as a platform end, also when
systemd has collected the unit and answers `Result=success`, so its restart waits the backoff and counts nothing
against the change.

#### Scenario: a collected unit {#coding-loop/FR-12291/S1}
- **GIVEN** a run unit that systemd-oomd ended and systemd collected
- **WHEN** the watch reads `Result=success` and the journal tail
- **THEN** the unit's class is `platform`

### Requirement: `coding-loop/FR-12466` - one reading of the host's memory pays for answers, then for loops

Where the watch starts units, it SHALL read once in each tick how many starts the host's memory pays for: none while
the hold of `coding-loop/FR-10147` stands, else as many as the room of the run slice fits (`testing/FR-9330`). It
SHALL start no more answers than that, and no more loops than the answers it started leave. The bounds of
`coding-loop/FR-733` and `coding-loop/FR-10184` stand beside it. A reading that is missing SHALL bound nothing.

#### Scenario: the answers come first {#coding-loop/FR-12466/S1}
- **GIVEN** two due answers, a ready change and free turns
- **WHEN** the watch ticks at 8191 MB of `MemAvailable`, or at 30000 MB with room in the slice for 0, 1, 2 or 3 starts
- **THEN** it starts no answer and no loop, or 0, 1, 2 and 2 answers, with one loop only at 3

### Requirement: `coding-loop/FR-12465` - a unit that outgrew the host's reserve is an inbox item

In each tick the watch SHALL open one inbox item for the orchestrator per live loop or answer unit of its repository
that holds more anonymous memory than the 8192 MB floor of `coding-loop/FR-10147`. The item SHALL name the unit and its MB. The
watch SHALL close it once the unit holds less or has ended. It SHALL stop no unit.

#### Scenario: a unit that outgrew the floor is one item until it shrinks {#coding-loop/FR-12465/S1}
- **GIVEN** a live answer unit of the repository, a lane and an answer unit of another repository
- **WHEN** the watch ticks while the answer holds 8192 MB and the other two 9000 MB, then 8193, 28545 and 100 MB
- **THEN** no item is open at first, one item names the unit at 8193 and at 28545 MB, and none is open at 100 MB

### Requirement: `coding-loop/FR-12500` - a run's own landing is not a hung turn

A live run unit whose branch stands in the repository's land queue under a live owner SHALL NOT be ended for silence at the turn bound, whether a lander works on that branch or no lander does. The silence bound of `coding-loop/FR-1993` SHALL still end it.

#### Scenario: a run's own landing inside the silence bound {#coding-loop/FR-12500/S1}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose branch is in the land queue under a live owner
- **WHEN** the watch ticks with no lander, and again while the lander works on the run's branch
- **THEN** the loop is left alone by both ticks and no `run_ended` item opens

#### Scenario: a landing past the silence bound {#coding-loop/FR-12500/S2}
- **GIVEN** the same run silent past the silence bound
- **WHEN** the watch ticks
- **THEN** the loop is ended and the reason names the silence bound

#### Scenario: no live landing of the run {#coding-loop/FR-12500/S3}
- **GIVEN** a live run silent past `limit_wait`, inside the silence bound, with no agent process, whose queue entry names a process that is gone, or whose branch is not in the queue
- **WHEN** the watch ticks
- **THEN** the loop is ended

### Requirement: `coding-loop/FR-12501` - a change starts again from the branch gc kept

Where the watch starts a change again from the branch of an earlier run and that branch is gone while `refs/loop-attic/<branch>` holds it, the watch SHALL start from the newest such attic ref.

#### Scenario: gc ran between the end and the start {#coding-loop/FR-12501/S1}
- **GIVEN** an orphaned run whose branch held a finished task commit, and a `gc` that moved the branch to the attic
- **WHEN** the watch ticks and the change runs
- **THEN** it starts from the attic ref and only the open task is done
