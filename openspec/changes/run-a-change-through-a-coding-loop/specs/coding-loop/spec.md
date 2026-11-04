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
coder's prompt SHALL hold the task's text and the brief of the contexts
it names, and SHALL NOT hold the gate's commands or their output before
they ran.

#### Scenario: a waiting task is skipped {#coding-loop/FR-002/S1}
- **WHEN** task 1.2 carries `{operator: ...}` and task 1.3 is open
- **THEN** the loop starts a run for 1.3 and none for 1.2

### Requirement: `coding-loop/FR-003` — the runner grades the coder's work

After each coder turn the run's check SHALL run `mix gatehouse.run GATE
--base BASE --json` in the worktree with `GATEHOUSE_ACTOR=agent`, where
GATE is `loop: [gate:]` (default `precommit`) and BASE the run's base,
and SHALL carry to the coder only each blocking finding's file, line and
message and its step's fix. `--json`, added by this change, SHALL print
one JSON line per step result holding its status, its findings and the
step's fix.

#### Scenario: a failing step {#coding-loop/FR-003/S1}
- **WHEN** the coder's diff fails `mix format --check-formatted`
- **THEN** the repair's input names the file and the fix, and the coder never saw the gate's command line

#### Scenario: a weakened test {#coding-loop/FR-003/S2}
- **WHEN** the coder's diff removes assertions (`verification/FR-1002`)
- **THEN** the check fails and the run's outcome, if it ends there, is refused for gaming

### Requirement: `coding-loop/FR-004` — a failed check goes back to the same coder session

A repair SHALL resume the coder's session of the same task with the
carried findings and the coder's last answer. When the repair bound is
spent the task SHALL park on a gate (`engine/FR-561`), and
the loop SHALL go on with the next open task.

#### Scenario: a repair {#coding-loop/FR-004/S1}
- **WHEN** the first check of a task fails and the second passes
- **THEN** both coder turns ran in one harness session

#### Scenario: the bound spent {#coding-loop/FR-004/S2}
- **WHEN** the check fails as many times as the bound allows
- **THEN** the task's run waits on a person, and the next open task's run starts

### Requirement: `coding-loop/FR-005` — a disputed contract parks its task, not the change

When the coder files a change request, the task's run SHALL wait with an
ask naming the request's file, and the loop SHALL go on with the next open
task. `mix lagrange.loop answer RUN` SHALL decide the ask and resume the
same coder session with the answer and the request's file.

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

### Requirement: `coding-loop/FR-008` — a loop outlives the terminal that started it

`mix lagrange.loop run --detach` SHALL start the loop as a process that
does not end with the terminal or the SSH connection that started it,
print the loop's id and return. `status` SHALL show a detached loop as
running, and `mix lagrange.loop stop LOOP` SHALL end it after the step
in progress, leaving every task run resumable with `--from`. The loop,
its worktrees, its database and its coder SHALL all be on one machine;
nothing of a run SHALL live on the machine a person drives it from.

#### Scenario: the connection drops {#coding-loop/FR-008/S1}
- **GIVEN** a person who ran `mix lagrange.loop run C --detach` over SSH
- **WHEN** the SSH connection closes while a task's coder turn is running
- **THEN** the turn finishes, its check runs, and a later `status` over a new connection shows the loop going on

#### Scenario: a stop between steps {#coding-loop/FR-008/S2}
- **GIVEN** a detached loop whose task 1.2 is in a coder turn
- **WHEN** a person runs `mix lagrange.loop stop` for that loop
- **THEN** the turn and its check complete, no next step starts, and `--from` that run continues task 1.2

### Requirement: `coding-loop/FR-009` — a person's chat drives the loop through its MCP server, and a coder cannot

`mix lagrange.loop mcp` SHALL serve the loop over MCP on standard input
and output, so a person's agent chat can start it over SSH without an
open port. Its tools SHALL be every `mix lagrange.loop` subcommand except
`mcp` and `setup`, each doing what the command line does. A coder's
session SHALL NOT reach this server.

#### Scenario: a chat answers an ask {#coding-loop/FR-009/S1}
- **GIVEN** a run waiting on an ask, and a chat connected to `mix lagrange.loop mcp` through SSH
- **WHEN** the chat calls the answer tool for that run with the person's words
- **THEN** the run resumes its coder's session with those words, as `mix lagrange.loop answer` would

#### Scenario: a coder cannot answer its own ask {#coding-loop/FR-009/S2}
- **GIVEN** a product whose project MCP settings name `mix lagrange.loop mcp`
- **WHEN** the loop starts a coder in that product's worktree
- **THEN** the coder's session lists none of the loop's tools

### Requirement: `coding-loop/FR-010` — a run that waits on a person tells them

When a run starts waiting on a person, the loop SHALL run the product's
configured `on_wait` command with the run, the task, the ask and the
path of any change request as JSON on its standard input. A failing or
missing command SHALL be a run event and SHALL NOT stop the loop.

#### Scenario: a change request reaches the person {#coding-loop/FR-010/S1}
- **GIVEN** `on_wait` set to a command that keeps its input
- **WHEN** the coder of task 2.1 files a change request
- **THEN** the command received the run, task 2.1, the ask and the request's path, and task 2.2's run started

#### Scenario: a broken notifier does not stop the loop {#coding-loop/FR-010/S2}
- **GIVEN** `on_wait` set to a command that exits non-zero
- **WHEN** a task parks on a spent bound
- **THEN** the log holds the failure as a run event, and the next open task's run starts

### Requirement: `coding-loop/FR-011` — a paused loop finishes its turn and starts nothing

A hold SHALL name its target (one loop, every loop on the machine, or a
target another requirement names: a rule, a stream, the steward), its
reason, who or what set it and when, and what lifts it: a person's
`resume`, a time, or a person's next commit on the base. A held target
SHALL let the step in progress and its check complete and start nothing
new. `mix lagrange.loop pause` and `resume` SHALL take `LOOP`, `--all`,
`--rule NAME` or `--stream NAME`; `resume` SHALL refuse an agent actor.
`status` SHALL list every hold. A paused loop SHALL stay running in
`status`, keep its runs, worktrees and coder sessions, and go on where it
stopped without `--from`. Pausing a paused loop and resuming a running
one SHALL change nothing.

#### Scenario: a pause mid-turn {#coding-loop/FR-011/S1}
- **GIVEN** a detached loop whose task 1.2 is in a coder turn and whose task 1.3 is open
- **WHEN** a person pauses that loop
- **THEN** the turn and its check complete, no run starts for 1.3, and `status` shows the loop paused by that person

#### Scenario: a resume {#coding-loop/FR-011/S2}
- **GIVEN** the loop paused after task 1.2 passed
- **WHEN** a person resumes it
- **THEN** the run for task 1.3 starts on the same branch, with no `--from`

#### Scenario: every loop at once {#coding-loop/FR-011/S3}
- **GIVEN** two loops on two products on one machine, both running
- **WHEN** a person runs `pause --all` and then `pause --all` again
- **THEN** both loops are paused once, and `log` holds one pause event for each

#### Scenario: an agent resumes {#coding-loop/FR-011/S4}
- **GIVEN** a loop a person paused
- **WHEN** `resume` runs for it with `GATEHOUSE_ACTOR=agent`
- **THEN** it refuses, and the loop stays paused

### Requirement: `coding-loop/FR-012` — the machine's limits hold the next turn, never the current one

`mix lagrange.loop limits` SHALL show and set the machine's limits: the
most coder turns that run at once, and the most tokens the machine's
coder turns may spend in a rolling window of a set length. The loop SHALL
start a coder turn only when every limit leaves room, and otherwise wait,
marked in `status` with the limit that holds it. A limit SHALL never cut
short a turn in progress. Tokens SHALL be counted from the usage each
coder turn reports; a turn that reports none SHALL be a run event, and
`status` SHALL show that window's count as incomplete. An unset limit
SHALL show as none, not as a number.

#### Scenario: one turn at a time {#coding-loop/FR-012/S1}
- **GIVEN** the limit of turns at once set to 1, and two loops on two changes
- **WHEN** both have an open task
- **THEN** one coder turn runs, the other loop's `status` names the turn limit, and its turn starts when the first turn ends

#### Scenario: the window spent {#coding-loop/FR-012/S2}
- **GIVEN** a token limit of 100000 per 5 hours, and coder turns in the last 5 hours that reported 100000 tokens
- **WHEN** a task's check fails and its repair is next
- **THEN** the repair waits, `status` names the token limit and when the window next has room, and the repair starts then in the same coder session

#### Scenario: a turn in progress {#coding-loop/FR-012/S3}
- **WHEN** the window's count crosses the token limit while a coder turn runs
- **THEN** the turn and its check complete, and only the next turn waits

### Requirement: `coding-loop/FR-013` — a spent subscription pauses the machine, it does not fail the task

When a coder turn ends refused for `:rate_limit` or `:quota`
(`model-access/FR-066`), the loop SHALL NOT count the turn against the
task's repair bound and SHALL NOT end as harness fault. It SHALL hold
every loop on the machine (`coding-loop/FR-011`) until the refusal's reset
time, or for the configured `limit_wait` when the refusal names none, run `on_wait` with
the reason and the time it resumes, and then resume the refused turn's
coder session.

#### Scenario: a limit mid-change {#coding-loop/FR-013/S1}
- **GIVEN** a task whose first check failed
- **WHEN** its repair turn is refused for `:quota` with a reset at 18:00
- **THEN** the loop waits until 18:00 with the task's repair count unchanged, `on_wait` received the reason and 18:00, and at 18:00 the repair resumes the same coder session

#### Scenario: the other loops on the machine {#coding-loop/FR-013/S2}
- **GIVEN** two loops on one machine
- **WHEN** a coder turn of the first is refused for `:quota`
- **THEN** the second starts no coder turn until the same reset time, and its turn in progress completes

#### Scenario: no reset time {#coding-loop/FR-013/S3}
- **GIVEN** `limit_wait` set to 30 minutes
- **WHEN** a coder turn is refused for `:rate_limit` with no reset time
- **THEN** the loops wait 30 minutes and then resume the refused session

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

### Requirement: `coding-loop/FR-019` — a reviewing agent judges the whole change before it is finished

When every task of a change has converged, the loop SHALL start a
reviewer: a fresh agent session, not the coder's, whose tools cannot
change the worktree, and whose prompt holds the change's proposal and
tasks, the specifications and contract it has, and the diff against the
base, and not the coder's sessions. The reviewer SHALL answer with findings shaped as the
gate's (file, line, message, fix) and a verdict. Blocking findings SHALL
go to a repair run with a fresh coder session that holds them, graded by
the gate as any task, and the reviewer SHALL judge again. Past
`review_rounds` (default 2) the change SHALL park with an ask naming the
open findings. For a change whose `blast_radius` is `critical`, the
reviewer SHALL run on a model other than the coder's, and the loop SHALL
refuse to start when the product's settings name the same model for
both.

#### Scenario: findings go back {#coding-loop/FR-019/S1}
- **GIVEN** a change whose tasks converged
- **WHEN** the reviewer returns one blocking finding
- **THEN** a repair run's coder receives that finding's file, line, message and fix, and after it converges the reviewer judges again

#### Scenario: the reviewer cannot write {#coding-loop/FR-019/S2}
- **WHEN** the scripted reviewer tries to edit a file in the worktree
- **THEN** the tool call is denied, the worktree is unchanged, and the denial is a run event

#### Scenario: a critical change on one model {#coding-loop/FR-019/S3}
- **GIVEN** a `critical` change and settings naming the same model for coder and reviewer
- **WHEN** the loop starts the change
- **THEN** it refuses naming both settings, and no coder turn ran

### Requirement: `coding-loop/FR-020` — the runner archives and merges a finished change

When the reviewer's verdict passes, the loop SHALL run the commands
`loop: [finish:]` names for the change's radius, archive the change with
`openspec archive` and `mix gatehouse.openspec.lock --write` in one commit
on the run's branch made with `GATEHOUSE_ACTOR=runner`, and land the
branch on the base (`coding-loop/FR-032`).
A rebase conflict, a failing gate after the rebase, or an archive that
`openspec archive` refuses SHALL go to a repair run with a fresh coder
session that holds the conflicting hunks or the findings, graded as any
task. Past `finish_repairs` (default 1) the change SHALL park with an ask
naming the files or findings, and leave the base unchanged. The loop
SHALL push only when the product's settings set `push: true`.

#### Scenario: a finished change {#coding-loop/FR-020/S1}
- **GIVEN** a change whose reviewer passed and whose base has not moved
- **WHEN** the finish runs
- **THEN** the base holds the change's commits and an archive commit, the change is under `openspec/changes/archive/`, the lock is rewritten, and nothing was pushed

#### Scenario: the base moved and conflicts {#coding-loop/FR-020/S2}
- **GIVEN** a commit on the base touching the same lines as the change
- **WHEN** the finish rebases
- **THEN** a repair run's coder receives the conflicting hunks, and when its resolution passes the gate the base is fast-forwarded; when it does not, the change parks with an ask naming the files and the base is unchanged

#### Scenario: a finish gate fails {#coding-loop/FR-020/S3}
- **GIVEN** a `critical` change and a finish gate for `critical` that fails
- **WHEN** the finish runs
- **THEN** the failure goes to a repair run as the reviewer's findings do, and nothing is archived

### Requirement: `coding-loop/FR-032` — a branch lands on the base one at a time

Landing a branch on the base SHALL, holding the repository's merge lock,
rebase the branch on the base, run `mix gatehouse.run FINISH_GATE` on it,
where FINISH_GATE is `loop: [finish_gate:]` (default `prepush`, which
grades the whole tree and not a diff), fast-forward the base to it, and
record the new head with the tree hash the gate passed on. Branches SHALL
land in the order they asked for the lock. A rebase conflict or a failing
gate SHALL leave the base unchanged and hand the conflicting hunks or the
findings back to the caller.

#### Scenario: two landings at once {#coding-loop/FR-032/S1}
- **GIVEN** two changes whose reviewers pass in the same minute
- **WHEN** both finishes land
- **THEN** the second rebases on the base the first fast-forwarded, and its gate runs after that rebase

#### Scenario: a red gate after the rebase {#coding-loop/FR-032/S2}
- **WHEN** the finish gate fails on a rebased branch
- **THEN** the base is unchanged, no head is recorded, and the caller holds the findings

### Requirement: `coding-loop/FR-026` — the runner owns the worktrees and branches it made

After the finish fast-forwards the base, the loop SHALL remove the run's
worktree and delete its branch. A parked run SHALL keep both, so `--from`
continues it. `mix lagrange.loop gc` SHALL remove worktrees and branches
of runs that ended and are merged or abandoned, and of `loop/` branches
already reachable from the base, and SHALL never touch a parked run, a
live run, or a branch the loop did not make. `--dry-run` SHALL print what
it would remove. A run whose runner died SHALL be reported by `gc` as
interrupted and left in place.

#### Scenario: after the merge {#coding-loop/FR-026/S1}
- **WHEN** a change's finish fast-forwards the base
- **THEN** `git worktree list` no longer shows the run's worktree and its `loop/` branch is gone

#### Scenario: gc leaves a parked run {#coding-loop/FR-026/S2}
- **GIVEN** one merged run, one parked run and a person's branch `fix-x`
- **WHEN** a person runs `gc`
- **THEN** only the merged run's worktree and branch are removed

#### Scenario: a runner that died {#coding-loop/FR-026/S3}
- **GIVEN** a run whose state is running and whose runner process is gone
- **WHEN** a person runs `gc --dry-run`
- **THEN** it names the run as interrupted and removes nothing

### Requirement: `coding-loop/FR-021` — the loop refuses to spend on a start that cannot finish

Before the first coder turn of a change, the loop SHALL check and refuse,
naming each failed check: the change fails `openspec validate --strict`;
the base ref is missing; a tool the product's settings name is missing;
the coder's environment holds a variable matching the product's
`forbidden_env` patterns; the loop's database is unreachable; a
`critical` change whose `finish: [critical:]` names no
`mix gatehouse.mutate` command; the base is red. The base SHALL count as
green when the loop recorded its head (`coding-loop/FR-020`), and
otherwise when the finish gate passes on the head in a scratch worktree.
A refusal SHALL spend no coder turn and SHALL be a run event.

#### Scenario: a credential in the environment {#coding-loop/FR-021/S1}
- **GIVEN** `forbidden_env: ["PROD_*"]` and `PROD_DATABASE_URL` set
- **WHEN** a person runs a change
- **THEN** the loop refuses naming the variable, not its value, and no coder turn ran

#### Scenario: a red base {#coding-loop/FR-021/S2}
- **WHEN** the base head is not recorded and the finish gate fails on it before any task
- **THEN** the loop refuses naming the gate's findings, so no coder repairs what it did not break

#### Scenario: a critical change without mutants {#coding-loop/FR-021/S3}
- **GIVEN** `finish: [critical: ["mix gatehouse.openspec.check"]]`
- **WHEN** a person runs a `critical` change
- **THEN** the loop refuses naming `finish: [critical:]`, and no coder turn ran

### Requirement: `coding-loop/FR-022` — the product pins the models

The product's loop settings SHALL name the model and effort of the coder
and the reviewer, and a start that names another SHALL be refused. Each
turn SHALL be a run event recording the model, effort, input and output
tokens, cost when the harness reports it, duration and number of tool
calls.

#### Scenario: an override {#coding-loop/FR-022/S1}
- **WHEN** a person runs a change with `--model` naming a model the settings do not
- **THEN** the loop refuses naming the setting

#### Scenario: a turn recorded {#coding-loop/FR-022/S2}
- **WHEN** a coder turn completes
- **THEN** `log` shows its model, effort, tokens, duration and tool calls

### Requirement: `coding-loop/FR-023` — a person or an agent reads a session as a digest

`mix lagrange.loop transcript RUN` SHALL print, from the turn streams the
loop recorded, a digest of each turn: tool calls counted by name, each
failed tool call with its message, each denial, the files changed, the
check's verdict and the tokens spent. `--task` SHALL narrow it to one
task, `--full` SHALL print the recorded stream, and `--search TEXT` SHALL
find turns across runs whose stream holds the text, naming run, task and
turn. The MCP server SHALL serve the same digest.

#### Scenario: a turn that kept failing {#coding-loop/FR-023/S1}
- **GIVEN** a task whose coder ran the same failing command four times
- **WHEN** a person reads its digest
- **THEN** the digest names the command, its count and its last error in one line, and its size does not grow with the command's output

#### Scenario: search across runs {#coding-loop/FR-023/S2}
- **WHEN** a person searches for a finding's message
- **THEN** each turn whose stream holds it is named by run, task and turn

### Requirement: `coding-loop/FR-024` — a report across runs says whether the loop pays

`mix lagrange.loop report` SHALL print, for runs in a period: tasks
converged and parked by reason, repairs per converged task, reviewer
rounds per change, denials by tool, tokens and cost per converged task,
and changes archived. A number whose turns did not report usage SHALL be
marked incomplete.

#### Scenario: a week {#coding-loop/FR-024/S1}
- **GIVEN** recorded runs of a week with two converged tasks and one parked
- **WHEN** a person runs `report --since 7d`
- **THEN** it shows two converged, one parked with its reason, and the repairs and tokens per converged task
