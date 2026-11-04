## Purpose

Run a product's OpenSpec change unattended through the engine, one task at
a time, on the machine that holds the checkout: the runner grades each turn with the
product's gate, a failed check returns to the same coder, and a task that
needs a person waits without stopping the rest of the change.

## ADDED Requirements

### Requirement: `coding-loop/FR-001` — a change runs in its own worktree and branch

`mix lagrange.loop run --change ID` SHALL create a worktree on a branch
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

After each coder turn the run's check SHALL run the configured gate in
the worktree with `GATEHOUSE_ACTOR=agent` and the run's base, and SHALL
carry to the coder only each blocking finding's file, line, message and
fix.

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
failed three times), refused for gaming, over budget, or harness fault, and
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
- **GIVEN** a person who ran `mix lagrange.loop run --change C --detach` over SSH
- **WHEN** the SSH connection closes while a task's coder turn is running
- **THEN** the turn finishes, its check runs, and a later `status` over a new connection shows the loop going on

#### Scenario: a stop between steps {#coding-loop/FR-008/S2}
- **GIVEN** a detached loop whose task 1.2 is in a coder turn
- **WHEN** a person runs `mix lagrange.loop stop` for that loop
- **THEN** the turn and its check complete, no next step starts, and `--from` that run continues task 1.2

### Requirement: `coding-loop/FR-009` — a person's chat drives the loop through its MCP server, and a coder cannot

`mix lagrange.loop mcp` SHALL serve the loop over MCP on standard input
and output, so a person's agent chat can start it over SSH without an
open port. Its tools SHALL be the loop's commands and no more: start a
change, list loops and runs, read a run's log, answer an ask, and stop a
loop; each SHALL do what the command line does. A coder's session SHALL
NOT reach this server.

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
