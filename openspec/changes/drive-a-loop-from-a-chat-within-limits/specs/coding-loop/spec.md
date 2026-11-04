## ADDED Requirements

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
target another requirement names, such as the change-request breaker of
`coding-loop/FR-036`), its
reason, who or what set it and when, and what lifts it: a person's
`resume`, a time, or a person's next commit on the base. A held target
SHALL let the step in progress and its check complete and start nothing
new. `mix lagrange.loop pause` and `resume` SHALL take `LOOP` or
`--all`, and the flag a later requirement adds for its target; `resume`
SHALL refuse an agent actor.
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

`mix lagrange.loop limits` SHALL show and set the most coder turns that
run at once on the machine. The loop SHALL start a coder turn only when
the limit leaves room, and otherwise wait, marked in `status` with the
limit that holds it. A limit SHALL never cut short a turn in progress.
An unset limit SHALL show as none, not as a number.

#### Scenario: one turn at a time {#coding-loop/FR-012/S1}
- **GIVEN** the limit of turns at once set to 1, and two loops on two changes
- **WHEN** both have an open task
- **THEN** one coder turn runs, the other loop's `status` names the turn limit, and its turn starts when the first turn ends

#### Scenario: a turn in progress {#coding-loop/FR-012/S3}
- **GIVEN** two coder turns running and the limit of turns at once set to 2
- **WHEN** a person lowers the limit to 1
- **THEN** both turns and their checks complete, and the next turn starts only when one turn is left running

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

### Requirement: `coding-loop/FR-037` — `status` shows what waits on a person

`status` SHALL show an inbox: each run that waits on a person, oldest
first, with its reason (an ask, a spent bound, a change request and the
exception that sent it to a person, or a held breaker) and a path to its
evidence (the change request's file, the open findings, or the run's
`log`). An item SHALL leave the inbox when its run stops waiting. The
`on_wait` input (`coding-loop/FR-010`) SHALL carry the same reason and
evidence as the item. The loop's agents SHALL get none of the loop's
tools (`coding-loop/FR-009/S2`): they hand results back as files and
their sessions' final answers.

#### Scenario: an escalated change request {#coding-loop/FR-037/S1}
- **GIVEN** a change request a reviewer rejected twice
- **WHEN** a person's chat calls `status`
- **THEN** the inbox lists the run with the reason "rejected twice" and the request's file, and `on_wait` received the same reason and file

#### Scenario: an answered item {#coding-loop/FR-037/S2}
- **GIVEN** an inbox holding one ask
- **WHEN** a person answers it
- **THEN** the next `status` shows an empty inbox
