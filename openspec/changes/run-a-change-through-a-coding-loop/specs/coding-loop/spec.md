## Purpose

Run a product's OpenSpec change unattended through the engine, one task at
a time, on the machine that holds the checkout: the runner grades each turn with the
product's gate, a failed check returns to the same coder, and a task that
needs a person waits without stopping the rest of the change.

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

### Requirement: `coding-loop/FR-002` — each open task is one run with one coder

The loop SHALL take a change's tasks in `tasks.md` order and start one
engine run for each task that is not ticked and waits on no one. The
coder SHALL run the product's own skill for its role, the one
`loop: [skills: [code:]]` names (default `openspec-apply-change`): its
first prompt SHALL invoke that skill with the change and the task's
number, followed by the handoff of `coding-loop/FR-033`, in a session
that loads the product's `CLAUDE.md`, hooks and settings
(`coding-loop/FR-007`). When the worktree holds no such skill under
`.claude/skills/`, the prompt SHALL hold the loop's built-in text
instead: the task's text, the brief of the contexts it names and the
handoff, and the fallback SHALL be a run event. Neither prompt SHALL
hold the gate's commands or their output before they ran.

#### Scenario: a waiting task is skipped {#coding-loop/FR-002/S1}
- **WHEN** task 1.2 carries `{operator: ...}` and task 1.3 is open
- **THEN** the loop starts a run for 1.3 and none for 1.2

#### Scenario: the product's skill {#coding-loop/FR-002/S2}
- **GIVEN** a worktree holding `.claude/skills/openspec-apply-change/SKILL.md`
- **WHEN** the loop starts task 2.1 of change C
- **THEN** the coder's first prompt invokes `openspec-apply-change` with C and 2.1 before the handoff, and holds no built-in task text

#### Scenario: no skill {#coding-loop/FR-002/S3}
- **GIVEN** a worktree with no skill the setting names
- **WHEN** the loop starts task 2.1
- **THEN** the coder's first prompt holds the built-in task text and the handoff, and `log` shows the fallback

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
the earlier transcript. When the restart's check fails too, the task
SHALL park on a gate (`engine/FR-561`) unless its coder filed a change
request (`coding-loop/FR-005`), and the loop SHALL go on with the next
open task.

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

The loop SHALL run the coder through the `:delegated_cli` tier on the
machine the loop runs on, with the worktree as the working directory and
the product's project settings loaded, and SHALL refuse to start on any
other tier.

#### Scenario: the product's hooks {#coding-loop/FR-007/S1}
- **WHEN** the product's agent settings hold a hook that denies a path, and the coder tries to read it
- **THEN** the read is denied as it would be in an attended session

#### Scenario: an API tier {#coding-loop/FR-007/S2}
- **WHEN** the loop's configuration names the `:api` tier
- **THEN** `mix lagrange.loop run` refuses to start and names the setting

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

### Requirement: `coding-loop/FR-022` — the product pins the models

The product's loop settings SHALL name the model and effort of the coder
and of the fallback (`loop: [models: [coder:, fallback:]]`), and a start
that names another SHALL be refused. A session SHALL keep one model from
its first turn to its last. Each turn SHALL be a run event recording the
model, effort, input, cache-read and output tokens, the cost the harness
reports (`total_cost_usd`), wall time and number of tool calls.

#### Scenario: an override {#coding-loop/FR-022/S1}
- **WHEN** a person runs a change with `--model` naming a model the settings do not
- **THEN** the loop refuses naming the setting

#### Scenario: a turn recorded {#coding-loop/FR-022/S2}
- **WHEN** a coder turn completes
- **THEN** `log` shows its model, effort, input, cache-read and output tokens, cost, wall time and tool calls

### Requirement: `coding-loop/FR-033` — each task starts a fresh session from a handoff the loop builds

Each task SHALL start a new coder session; only the repairs of
`coding-loop/FR-004` and the answer of `coding-loop/FR-005` SHALL resume
one. Before the task's first turn the runner SHALL run the task's check
on the current tree, and its first prompt SHALL hold a handoff the loop
builds from files and git, not from a transcript: the change's files,
`git log` of the run's branch since the base, the ticked and open tasks,
that check's findings, and the previous task's closing note. Each coder
session SHALL end its task with a final JSON answer, validated against
the loop's schema, holding a closing note (what was done, what is
fragile, what is next), stored as a run event. Every session of one role
SHALL start with the same system prompt and tool set. A task that parks
SHALL leave the worktree at the branch tip, with its diff kept under a
ref of its run that the answer restores before its session resumes.

#### Scenario: the next task's handoff {#coding-loop/FR-033/S1}
- **GIVEN** task 1.1 converged with a closing note
- **WHEN** task 1.2's run starts
- **THEN** its coder runs in a new session in the same worktree and branch, and its first prompt holds the branch's log since the base and 1.1's closing note

#### Scenario: a red tree at the start {#coding-loop/FR-033/S2}
- **GIVEN** a tree whose check fails before task 1.2's first turn
- **WHEN** task 1.2 starts
- **THEN** its first prompt holds that check's findings, and the task is committed only after a check passes on the whole tree

#### Scenario: a parked task's diff {#coding-loop/FR-033/S3}
- **GIVEN** task 2.1 parks with an uncommitted diff and task 2.2 is open
- **WHEN** task 2.2 starts and a person later answers 2.1
- **THEN** 2.2 starts on the branch tip without 2.1's diff, and 2.1's session resumes on a tree holding its diff again

#### Scenario: one prefix per role {#coding-loop/FR-033/S4}
- **WHEN** the coders of tasks 1.1 and 1.2 start
- **THEN** both invocations carry the same system prompt and tool set, and differ only in the prompt

### Requirement: `coding-loop/FR-034` — `status` says what each closed task cost and whether the loop's steps pay

`mix lagrange.loop status` SHALL show, per change, the input, cache-read
and output tokens, the cost and the wall time per closed task, and, over
the last 20 closed tasks on the machine: the share whose first check
passed, the repair rounds per task, how many restarts ran and how many of
them converged. When fewer than 20% of the restarts among those tasks
converged, `status` SHALL name the removal rule "restart rarely pays"
with its figures. A figure from turns that reported no usage SHALL be
marked incomplete.

#### Scenario: tokens per closed task {#coding-loop/FR-034/S1}
- **GIVEN** a change with two closed tasks whose turns reported 30000 and 50000 tokens
- **WHEN** a person runs `status`
- **THEN** it shows 40000 tokens per closed task with the input, cache-read and output split, and the cost

#### Scenario: a restart that rarely pays {#coding-loop/FR-034/S2}
- **GIVEN** 20 closed tasks with ten restarts, one of which converged
- **WHEN** a person runs `status`
- **THEN** it names the removal rule "restart rarely pays" with one of ten restarts converged
