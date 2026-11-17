# coding-loop Specification

## Purpose

The coding loop runs a change through an agent from a person's chat, within limits the person sets: the orchestrator skill, the lane protocol and the loop's MCP server. This spec holds the loop's requirements that have landed so far, starting with installing the shipped skills and the loop's MCP entry for Claude Code and Cursor.

## Requirements

### Requirement: `coding-loop/FR-128` - one command installs the shipped skills for Claude Code and Cursor

`mix gatehouse.openspec.skills --agents AGENTS` SHALL copy every skill
folder under the gatehouse-openspec package's `priv/claude_plugin/skills/`
that the run's role takes (`coding-loop/FR-380`, `coding-loop/FR-383`)
into each named agent's skill folder under the scope's root: the project
directory for `--scope project` (the default), the home directory for
`--scope user`. `claude` SHALL be served from `.claude/skills/<name>/`,
`cursor` from `.cursor/skills/<name>/`, and `codex` and `agents` from
`.agents/skills/<name>/`, one copy per folder; `cursor` SHALL get no
copy of its own when another agent of the run writes `.claude/skills/`
or `.agents/skills/`, because Cursor reads both. The command SHALL record
each file it writes, by path relative to the root and SHA-256 of what it
wrote, in its role's record under the root, and a second run with an
unchanged source SHALL write nothing. An unknown agent SHALL be refused
before anything is written.

#### Scenario: a fresh install for both agents {#coding-loop/FR-128/S1}
- **GIVEN** a project with no `.claude/skills/` or `.cursor/skills/`
- **WHEN** `mix gatehouse.openspec.skills --agents claude,cursor` runs
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md` and its references equal the shipped files, `.cursor/skills/` does not exist, and `.gatehouse/skills.json` records every written file with its SHA-256

#### Scenario: Cursor alone {#coding-loop/FR-128/S2}
- **GIVEN** a project with no installed skills
- **WHEN** the command runs with `--agents cursor`
- **THEN** `.cursor/skills/lagrange-orchestrator/SKILL.md` equals the shipped file and `.claude/skills/` does not exist

#### Scenario: a rerun writes nothing {#coding-loop/FR-128/S3}
- **GIVEN** a project where the command ran and nothing changed since
- **WHEN** it runs again
- **THEN** it reports nothing written, and no installed file's modification time changed

#### Scenario: Codex and the shared folder get one copy {#coding-loop/FR-128/S4}
- **GIVEN** a project with no installed skills
- **WHEN** the command runs with `--agents claude,codex,agents,cursor`
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md` and `.agents/skills/lagrange-orchestrator/SKILL.md` equal the shipped file, `.cursor/skills/` does not exist, and the record names each `.agents/skills/` file once

### Requirement: `coding-loop/FR-129` - the install never overwrites a file it did not write

Before writing a target file the command SHALL compare it with its
record. A target that exists and is not recorded SHALL be reported as
foreign and left. A recorded target whose content no longer matches the
recorded SHA-256 SHALL be reported as edited and left. A recorded target
that matches its record SHALL be replaced when the shipped file changed.
A report of a foreign or edited file SHALL name the file and SHALL make
the command exit non-zero after it has written every other file.

#### Scenario: a hand-edited installed file {#coding-loop/FR-129/S1}
- **GIVEN** an installed `SKILL.md` that a person edited afterwards, and a shipped `SKILL.md` that changed since the install
- **WHEN** the command runs
- **THEN** it reports the file as edited, the person's text is still there, and the command exits non-zero

#### Scenario: a file someone else put there {#coding-loop/FR-129/S2}
- **GIVEN** a project whose `.claude/skills/lagrange-orchestrator/SKILL.md` exists with no record
- **WHEN** the command runs with `--agents claude`
- **THEN** it reports the file as foreign and leaves its content unchanged

#### Scenario: a shipped update reaches an untouched copy {#coding-loop/FR-129/S3}
- **GIVEN** an installed copy nobody edited, and a shipped reference that changed since
- **WHEN** the command runs
- **THEN** the installed reference equals the new shipped file and the record holds its new SHA-256

### Requirement: `coding-loop/FR-130` - `--check` reports drift and `--uninstall` removes only the command's own files

`--check` SHALL write nothing and SHALL name each target that is missing,
outdated (recorded and unedited, but the shipped file changed), edited
or foreign, exiting non-zero when it names any. `--uninstall` SHALL
remove each recorded file that still matches its record and its record
entry, SHALL leave and report each edited one, SHALL remove a skill
folder it leaves empty, and SHALL remove the record when no entry is
left.

#### Scenario: a clean install checks clean {#coding-loop/FR-130/S1}
- **GIVEN** a fresh install
- **WHEN** `--check` runs
- **THEN** it names nothing and exits zero

#### Scenario: drift is named, not fixed {#coding-loop/FR-130/S2}
- **GIVEN** an install with one file deleted, one edited and the shipped skill changed in a third
- **WHEN** `--check` runs
- **THEN** it names the first as missing, the second as edited and the third as outdated, exits non-zero, and no file changed

#### Scenario: uninstall keeps an edited file {#coding-loop/FR-130/S3}
- **GIVEN** an install with one edited file
- **WHEN** `--uninstall` runs
- **THEN** every other installed file is gone, the edited file remains and is reported, and the record holds only its entry

### Requirement: `coding-loop/FR-131` - the install registers the loop's MCP server for each agent once the loop exists

At project scope, when `Mix.Tasks.Lagrange.Loop` loads in the project,
the command with `--role operator` SHALL set the `lagrange-loop` entry of
`mcpServers` to `{"command": "mix", "args": ["lagrange.loop", "mcp"]}`
in `.mcp.json` for `claude` and in `.cursor/mcp.json` for `cursor`,
creating the file when it is missing and keeping every other key, and
SHALL write `.codex/config.toml` holding a `[mcp_servers.lagrange-loop]`
table with the same command and arguments for `codex` when that file is
missing. It SHALL record each entry's SHA-256 under the same rules as a
file: an entry it did not write or that changed since is reported and
left. The loop role SHALL write no MCP entry. When the module does not
load it SHALL write no MCP entry and SHALL say the loop is not
installed. At user scope it SHALL write no MCP entry and SHALL print the
`claude mcp add` command for the person to run in a project.
`--uninstall` SHALL remove an entry that matches its record.

#### Scenario: both agents get the entry {#coding-loop/FR-131/S1}
- **GIVEN** a project whose `.mcp.json` holds another server, and a loadable loop module
- **WHEN** the command runs with `--role operator --agents claude,cursor`
- **THEN** `.mcp.json` holds the other server unchanged and the `lagrange-loop` entry, and `.cursor/mcp.json` holds the `lagrange-loop` entry

#### Scenario: no loop, no entry {#coding-loop/FR-131/S2}
- **GIVEN** a project where the loop module does not load
- **WHEN** the command runs with `--role operator`
- **THEN** no `.mcp.json` or `.cursor/mcp.json` exists and the output says the loop is not installed

#### Scenario: a person's own entry {#coding-loop/FR-131/S3}
- **GIVEN** a `.cursor/mcp.json` whose `lagrange-loop` entry a person wrote over SSH, with no record
- **WHEN** the command runs with `--role operator --agents cursor`
- **THEN** the entry is unchanged and reported as foreign

#### Scenario: the loop role removes the entry it recorded {#coding-loop/FR-131/S4}
- **GIVEN** a `.mcp.json` holding only the `lagrange-loop` entry, recorded in `.gatehouse/skills.json` by an earlier install, and a loadable loop module
- **WHEN** the command runs with `--agents claude`
- **THEN** `.mcp.json` does not exist and the record holds no `.mcp.json#lagrange-loop` row

#### Scenario: Codex gets its own config file {#coding-loop/FR-131/S5}
- **GIVEN** a project with no `.codex/` and a loadable loop module
- **WHEN** the command runs with `--role operator --agents codex`
- **THEN** `.codex/config.toml` holds `[mcp_servers.lagrange-loop]`, `command = "mix"` and `args = ["lagrange.loop", "mcp"]`, and a second run writes nothing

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

### Requirement: `coding-loop/FR-234` - a blocked task parks with its blocker

The coder's closing note SHALL take an optional string `blocked`, and the
coder's system prompt SHALL tell it to set `blocked` to the blocker when the
task cannot be done in this checkout. When a partial note sets a non-blank
`blocked`, the runner SHALL keep the run's diff, park the task with the ask
`blocked: task ID: TEXT`, record the overflow event with outcome `blocked`,
and SHALL NOT commit a stable part or add a subtask. A stable part SHALL NOT
consist only of the change's own `tasks.md`, and its subtask SHALL be added
directly under its task's current line. The store's atom attributes SHALL
name their closed sets so every stored value loads.

#### Scenario: a blocked note parks the task {#coding-loop/FR-234/S1}
- **GIVEN** a partial note with `blocked: "change x has not landed"` and no `rest_tokens`
- **WHEN** the task overflows
- **THEN** the run is parked with ask `blocked: task 1.1: change x has not landed`, the event outcome is `blocked`, and no stable-part commit exists

#### Scenario: progress text is no stable part {#coding-loop/FR-234/S2}
- **GIVEN** a partial note whose `stable_files` is only the change's `tasks.md`
- **WHEN** the task overflows
- **THEN** no subtask is added and no stable-part commit is made

#### Scenario: the subtask lands under its task {#coding-loop/FR-234/S3}
- **GIVEN** an earlier task of the run lengthened `tasks.md`
- **WHEN** a later task commits a stable part
- **THEN** its subtask line follows that task's own line

#### Scenario: stored atoms load {#coding-loop/FR-234/S4}
- **GIVEN** a run stored with radius `coupled` and a loop with outcome `waiting`
- **WHEN** they are read through Ash
- **THEN** they load as atoms, and every atom attribute of the store names its closed set

#### Scenario: the engine's stored atoms name their sets {#coding-loop/FR-234/S5}
- **GIVEN** the experiment's `stop_code` and a host consumption row's `unit`
- **WHEN** their attribute constraints are read
- **THEN** each lists its closed set of values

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
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be TEXT alone, with no change or task prefix (the `Change:` and `Task:` trailers carry them), TEXT being the first sentence of the task's first line, cut at a word
boundary to at most 50 characters, so the subject is within the 72 characters the commit-msg hook allows for any change name; the trailers `Change:` and `Task:` SHALL
follow as before.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task "Prove the test kit under rootless, after 3.5. As each account starts it runs more"
- **WHEN** its commit message is built
- **THEN** the subject is `Prove the test kit under rootless, after 3.5`, and a longer sentence ends at the last whole word within 50 characters

#### Scenario: every open change name fits the hook {#coding-loop/FR-237/S3}
- **GIVEN** every change name under `openspec/changes` including the longest, and a task text of 90 characters
- **WHEN** `TaskCommit.message/3` builds each message
- **THEN** every subject is 72 characters or fewer, and the commit-msg hook accepts it

#### Scenario: the loop writes it {#coding-loop/FR-237/S2}
- **GIVEN** a loop run of a task with a long text
- **WHEN** the task commits
- **THEN** the commit subject is the short subject

### Requirement: `coding-loop/FR-235` - the loop skips the tasks it cannot do

The task picker SHALL start no run for an open task whose text marks it
attended (`{person: ...}` or `(attended`), nor for one that names a change as
a precondition with `lands` or `has landed` while that change is still under
`openspec/changes/`. The loop SHALL record a `skipped` event with the reason
for each, go on to the next task, and `mix lagrange.loop status` SHALL list
each skipped task once with its reason. A change with a skipped task SHALL end
`waiting`, SHALL NOT be finished or landed, and SHALL hold its dependents.

#### Scenario: an attended task is skipped {#coding-loop/FR-235/S1}
- **GIVEN** tasks 1.1 `(attended, {person: machine})` and 1.2 plain
- **WHEN** the loop runs the change
- **THEN** only 1.2 gets a run, a `skipped` event names 1.1 as attended, status lists it, and the loop ends `waiting`

#### Scenario: a task after an unlanded change is skipped {#coding-loop/FR-235/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." and `openspec/changes/x` exists
- **WHEN** the loop picks tasks
- **THEN** 1.1 is skipped with reason "waits for x to land"; once `x` is archived 1.1 is picked

#### Scenario: all tasks skipped ends waiting {#coding-loop/FR-235/S3}
- **GIVEN** a change whose every open task is attended
- **WHEN** the loop runs it
- **THEN** no run starts, no finish gate runs, and the outcome is `waiting`

### Requirement: `coding-loop/FR-238` - status shows a red main when the mirror records one

`mix lagrange.loop status` SHALL, when the repository's `origin` is an existing local directory holding `lagrange-green-failed`, show a line `Red main: <sha> <log path or reason>` from that file before the runs, and `status --json` SHALL carry the same text as `red_main`. It SHALL show nothing when there is no such file or `origin` is not a local directory.

#### Scenario: a marker in the mirror shows the sha and the log path {#coding-loop/FR-238/S1}
- **GIVEN** a checkout whose `origin` is a directory holding `lagrange-green-failed` with a sha and a log path
- **WHEN** `status` is reported
- **THEN** the report and the JSON carry the sha and the log path on a `Red main:` line

#### Scenario: no marker shows nothing {#coding-loop/FR-238/S2}
- **GIVEN** a checkout whose `origin` is a directory without the file, and another with no origin
- **WHEN** `status` is reported
- **THEN** neither report has a `Red main:` line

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

### Requirement: `coding-loop/FR-246` - a change to the loop's accounting lands after one real attended turn

`mix lagrange.loop rehearse CHANGE` SHALL create a scratch repository with a
one-task fixture change, SHALL run `mix lagrange.loop run` on it attended with
the cheapest model of the loop's model table, and SHALL write
`openspec/changes/CHANGE/rehearsal.txt` with the agent CLI version, the model,
the tree hash of `packages/lagrange_loop/lib` it ran on, and the status lines
`mix lagrange.loop status` printed for the run. A `precommit` step SHALL fail
a diff that changes `runner.ex`, `prompt.ex`, `status.ex` or a file under
`agent/` in `packages/lagrange_loop/lib/lagrange/loop/` when the change named
by the branch carries no `rehearsal.txt` or one whose tree hash differs from
the tree being committed, and SHALL name `mix lagrange.loop rehearse CHANGE`
as the fix. The step SHALL read the `rehearsal.txt` of a change already
archived, `openspec/changes/archive/*-CHANGE/rehearsal.txt` (the newest
match), when the open directory has none. At `precommit` the step SHALL judge only the changes whose directory under `openspec/changes/` the diff touches or that a `Change:` trailer names; in `prepush` it SHALL judge every open change with a `rehearsal.txt`. `mix lagrange.land` SHALL judge every open change too, and when it finds stale rehearsals it SHALL run `mix lagrange.loop rehearse CHANGE` for each as the orchestrator actor on the land tree and commit the new `rehearsal.txt` files there, instead of failing.
The step SHALL NOT name a change whose `.openspec.yaml` reads `status: draft`
because the diff touches its directory, in `prepush`, at `precommit` and in
the landing's set; a change a `Change:` trailer of the range names is still
named, draft or not.
A lane hand-back for such a change
SHALL quote the status lines.

#### Scenario: an accounting diff without a rehearsal fails the step {#coding-loop/FR-246/S1}
- **GIVEN** a branch of change `c` whose diff changes `packages/lagrange_loop/lib/lagrange/loop/runner.ex`, and no `openspec/changes/c/rehearsal.txt`
- **WHEN** `precommit` runs
- **THEN** the `loop.rehearsal` step fails naming `mix lagrange.loop rehearse c`

#### Scenario: a rehearsal of another tree fails, one of this tree passes, other diffs need none {#coding-loop/FR-246/S2}
- **GIVEN** the same branch with a `rehearsal.txt` whose tree hash is that of the base, then one whose tree hash is that of the committed `packages/lagrange_loop/lib`, then a branch whose diff changes only `packages/lagrange_loop/test/`
- **WHEN** `precommit` runs on each
- **THEN** the first fails naming `mix lagrange.loop rehearse c`, the second passes, and the third passes with no `rehearsal.txt`

#### Scenario: a rehearsal runs one real turn and records its status lines {#coding-loop/FR-246/S3}
- **GIVEN** a signed-in agent CLI, in the `integration_cli` tier
- **WHEN** a person runs `mix lagrange.loop rehearse c`
- **THEN** the scratch loop converges its one task, and `openspec/changes/c/rehearsal.txt` holds the CLI version, the cheapest model, the tree hash of `packages/lagrange_loop/lib` and a `status` session line with `peak` and `budget`

#### Scenario: an archived change's rehearsal is read {#coding-loop/FR-246/S4}
- **GIVEN** a branch whose diff changes `runner.ex`, a commit naming change `c`, and `c` archived under `openspec/changes/archive/` with a `rehearsal.txt`
- **WHEN** `precommit` runs with that file's tree hash first that of the committed `packages/lagrange_loop/lib`, then another tree
- **THEN** the first passes and the second fails naming `mix lagrange.loop rehearse c`

#### Scenario: precommit leaves untouched changes alone {#coding-loop/FR-246/S5}
- **GIVEN** a diff that changes `runner.ex` and `openspec/changes/c/`, and open changes `x` and `y` whose `rehearsal.txt` records an older tree
- **WHEN** `precommit` runs
- **THEN** the `loop.rehearsal` step judges `c` alone and does not name `x` or `y`

#### Scenario: prepush judges the whole set {#coding-loop/FR-246/S6}
- **GIVEN** the same tree
- **WHEN** `prepush` runs
- **THEN** the step fails naming `x` and `y` with `mix lagrange.loop rehearse` as the fix

#### Scenario: land rehearses what is stale {#coding-loop/FR-246/S7}
- **GIVEN** a land tree where open changes `x` and `y` hold a stale `rehearsal.txt`
- **WHEN** `mix lagrange.land` reaches its gates
- **THEN** it rehearses `x` and `y` as the orchestrator actor on that tree, commits both `rehearsal.txt` files there, and goes on to the gates

#### Scenario: a draft change is not rehearsed, an approved one is {#coding-loop/FR-246/S8}
- **GIVEN** a diff that changes `runner.ex` and touches `openspec/changes/d/` with `status: draft` and `openspec/changes/a/` with `status: approved`, and no `rehearsal.txt` for either
- **WHEN** the step judges the range in `prepush` and `pending/2` lists the changes to rehearse
- **THEN** both name `a` and neither names `d`, and a commit with a `Change: d` trailer makes both name `d` too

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

### Requirement: `coding-loop/FR-250` - an undelivered answer waits

The loop SHALL find the program it starts for a coder turn before it
starts it, and a program it cannot find SHALL end the turn as a harness
fault that names the program, never as an agent exit. A harness fault
on the turn that carries a person's answer SHALL leave the run waiting
on its ask, with its kept diff, its session and its branch as they were
before the answer, and with the answer in the run's log. `mix
lagrange.loop answer` SHALL then exit non-zero and say that the answer
was not delivered and that the run still waits.

#### Scenario: the agent CLI is not on PATH {#coding-loop/FR-250/S1}
- **GIVEN** the agent CLI's executable is found nowhere on `PATH`
- **WHEN** a coder turn starts
- **THEN** the turn returns a harness fault naming the executable,
  and no agent exit status

#### Scenario: an answer that cannot start {#coding-loop/FR-250/S2}
- **GIVEN** a run waiting on a person with a kept diff
- **WHEN** a person answers it and the agent CLI cannot be found
- **THEN** the run still waits with the same ask, kept diff and
  session, its branch head is unchanged, its worktree is clean, the
  log holds the answer, and `answer` returns an error saying the
  answer was not delivered

#### Scenario: answering again delivers {#coding-loop/FR-250/S3}
- **GIVEN** the run of S2
- **WHEN** the person answers again with the agent CLI found
- **THEN** the coder resumes the run's session with the kept diff
  restored and the answer in its input

#### Scenario: a rewrite that cannot start {#coding-loop/FR-250/S4}
- **GIVEN** a run waiting on an overflow's ask, a stable part committed
- **WHEN** a person answers `rewrite: REASON` and the agent CLI cannot
  be found
- **THEN** the run still waits on the overflow's ask and its branch
  head is unchanged, so the stable part is not reverted

### Requirement: `coding-loop/FR-248` - an ask the picker now skips is withdrawn

The loop SHALL withdraw a waiting run whose task is open and the task
picker of `coding-loop/FR-235` now skips, at each watch tick and on
`mix lagrange.loop status` and `mix lagrange.loop inbox`. A withdrawn run
SHALL end with the ask `withdrawn: REASON`, REASON being the picker's skip
reason, SHALL leave the inbox, and SHALL be recorded as a `skipped` event
with that reason, so `status` lists it under "Skipped:". `inbox` SHALL
print one `withdrawn` line with the reason for each run it withdraws. A
waiting run whose task the picker would run SHALL stay waiting. The task
stays open in `tasks.md`, and the next loop of its change SHALL pick it
once the reason clears.

#### Scenario: an ask on an attended task is withdrawn {#coding-loop/FR-248/S1}
- **GIVEN** change `c` with tasks 1.1 `(attended, {person: machine})` and 1.2 plain, and a waiting run with an ask for each
- **WHEN** the waiting runs are checked
- **THEN** run 1.1 ends with the ask `withdrawn: attended: ...`, run 1.2 stays waiting, the inbox lists only 1.2's ask, `status` lists `c 1.1: attended` under "Skipped:", and a second check withdraws nothing

#### Scenario: an ask waiting on an unlanded change is withdrawn and picked again {#coding-loop/FR-248/S2}
- **GIVEN** task 1.1 "After `x` lands, ..." with a waiting run, and `openspec/changes/x` exists
- **WHEN** the waiting runs are checked, and later `x` is archived
- **THEN** the run ends with the ask `withdrawn: waits for x to land ...` and leaves the inbox, and after the archive the picker picks 1.1

#### Scenario: the watch's tick withdraws {#coding-loop/FR-248/S3}
- **GIVEN** an attended task with a waiting run
- **WHEN** the watch reads the base
- **THEN** the run ends withdrawn and the inbox lists no ask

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

### Requirement: `coding-loop/FR-266` - landing rehearses every change whose rehearsal is missing or stale

`mix lagrange.land` SHALL rehearse, before its gates, each open change whose
`rehearsal.txt` is missing or records another tree of
`packages/lagrange_loop/lib` than the landing tree, the set the
`loop.rehearsal` step of `prepush` fails on, and commit each file written.

#### Scenario: a change with no rehearsal is rehearsed {#coding-loop/FR-266/S1}
- **GIVEN** an open change with no `rehearsal.txt`, and one whose file records another tree
- **WHEN** `mix lagrange.land` reaches its rehearsal step
- **THEN** both are rehearsed and a `rehearsal.txt` of each is committed before the gates run

### Requirement: `coding-loop/FR-267` - a task commit passes the test-integrity guard

`mix gatehouse.openspec.task_commit` SHALL run the `test_integrity` step as an
agent before it commits, and SHALL refuse, with the step's message and
nothing committed, when the step fails.

#### Scenario: a task commit that deletes assertions is refused {#coding-loop/FR-267/S1}
- **GIVEN** a staged diff that removes assertion lines from a test file and changes no more than the hook's rule allows
- **WHEN** `task_commit` runs
- **THEN** it exits non-zero with the `test_integrity` message and `HEAD` is unchanged

### Requirement: `coding-loop/FR-255` — landing fetches deps after a merge that changed a lock

After each merge into the landing tree, `mix lagrange.land` SHALL run
`mix deps.get` in the directory of every `mix.lock` that merge changed,
before the next gate, and SHALL run it for no merge that left every
`mix.lock` unchanged. A `mix deps.get` that fails SHALL stop the command
with its output, the directory and the fix, before any gate runs.

#### Scenario: a branch changed the lock {#coding-loop/FR-255/S1}
- **WHEN** a landed branch changes `mix.lock`
- **THEN** `mix deps.get` runs in the land tree before the first gate

#### Scenario: main changed the lock before the run {#coding-loop/FR-255/S2}
- **WHEN** `origin/main` changed `mix.lock` before `mix lagrange.land` runs
- **THEN** `mix deps.get` runs before the first gate

#### Scenario: main changed the lock during the gates {#coding-loop/FR-255/S3}
- **WHEN** `origin/main` changes `mix.lock` while the gates run
- **THEN** `mix deps.get` runs after the first round and before the second round's gates

#### Scenario: no lock changed {#coding-loop/FR-255/S4}
- **WHEN** a moved `origin/main` leaves every `mix.lock` unchanged
- **THEN** `mix deps.get` does not run

#### Scenario: deps.get fails {#coding-loop/FR-255/S5}
- **WHEN** `mix deps.get` exits non-zero
- **THEN** the command fails naming `mix deps.get`, the directory and the fix, and no gate runs

### Requirement: `coding-loop/FR-263` - a gate run keeps its whole output in a file outside the worktree

Every gate run the loop starts (a task gate, the finish gate, a plan
run's gate, the preflight's proof of the base) SHALL write the whole
output of the gate command, standard output and standard error, to a file
under the `gates` directory of the host profile's `root`, named by the
run or loop, the gate and the first seven characters of the commit it
graded, and SHALL return the file's path as `log` in the check. A second
run of the same name SHALL NOT overwrite the first. Removing the run's
worktree SHALL NOT remove the file. A log that cannot be written SHALL
NOT fail the check; its `log` is nil.

#### Scenario: a failed gate's output outlives its worktree {#coding-loop/FR-263/S1}
- **GIVEN** a gate command that prints a line `boom: the real reason` on standard error and exits 1 in a scratch worktree
- **WHEN** the loop runs the gate and then removes the worktree
- **THEN** the check's `log` names a file outside the worktree that holds `boom: the real reason`, and the file still exists

#### Scenario: a repeat run keeps the first log {#coding-loop/FR-263/S2}
- **WHEN** the loop runs the same gate on the same commit twice
- **THEN** two files exist and each holds its own run's output

### Requirement: `coding-loop/FR-264` - a message that cites a failed gate names its log and, without a finding, shows the output's tail

Every refusal, park, hand-back finding and run event that cites a failed
gate SHALL name the gate's log path. When the gate failed and no finding
parsed from its output, the message SHALL carry the last 20 lines of the
output in place of a bare "failed".

#### Scenario: a base proof that parsed nothing says why {#coding-loop/FR-264/S1}
- **GIVEN** a finish gate on the base that exits 1 and prints 30 lines, the last of which is `mix: cannot compile`, with no `--json` step line
- **WHEN** the preflight refuses the start because the base is red
- **THEN** the refusal names the log path and carries the last 20 of those lines, `mix: cannot compile` among them, and not the first 10

#### Scenario: a park for a red task gate names the log {#coding-loop/FR-264/S2}
- **GIVEN** a task gate that fails with parsed findings and the coder cannot fix them within its attempts
- **WHEN** the runner parks the task
- **THEN** the park's reason names the gate's log path

### Requirement: `coding-loop/FR-265` - each gate run is one run event

Each gate run SHALL record one run event `gate_run` with the gate, the
exit status, the duration in milliseconds and the log path, whether it
passed or not, so that `mix lagrange.loop log` prints it among the loop's
steps.

#### Scenario: the log shows the gate trace {#coding-loop/FR-265/S1}
- **GIVEN** a loop whose task gate failed once and passed on the second run
- **WHEN** a person runs `mix lagrange.loop log`
- **THEN** it prints two `gate_run` lines in order, the first with a non-zero `exit`, the second with `exit=0`, each with `gate`, `duration_ms` and `log`

### Requirement: `coding-loop/FR-259` - a loop session loads no MCP server

Every coder and reviewer turn SHALL start the agent CLI with
`--strict-mcp-config` and no `--mcp-config`, so that no MCP server from
the repository, the user or a plugin loads into the session.

#### Scenario: a turn's argv carries --strict-mcp-config {#coding-loop/FR-259/S1}
- **GIVEN** a turn request for any role
- **WHEN** the loop builds the agent CLI's argv
- **THEN** the argv contains `--strict-mcp-config` and does not contain `--mcp-config`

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

### Requirement: `coding-loop/FR-271` - a waiting change's item names the root cause it waits on

The watch SHALL give each approved change it does not start a waiting
reason that names why the blocker is still open. For a dependency that
has no open task and is not archived, the reason SHALL say so. For a
dependency that is a draft, it SHALL say that. For a dependency that
itself waits, it SHALL name that dependency's own cause. An approved change whose code loop
ended failed or stalled, and which the watch does not start again, SHALL
wait with a reason that names the loop, its outcome and when it ended.
It SHALL NOT drop out of the waiting list.

#### Scenario: a dependency finished but not archived {#coding-loop/FR-271/S1}
- **GIVEN** approved change B that depends on approved change A, and A has every task ticked and is not archived
- **WHEN** the watch ticks
- **THEN** B's open `wait` item reads that B waits on A, which has no open task and is not archived

#### Scenario: a chain names the first cause {#coding-loop/FR-271/S2}
- **GIVEN** approved C that depends on approved B, which depends on draft A
- **WHEN** the watch ticks
- **THEN** C's reason names B and that B waits on A, a draft

#### Scenario: a failed loop's change stays in the list {#coding-loop/FR-271/S3}
- **GIVEN** approved change D whose only code loop ended `failed`
- **WHEN** the watch ticks
- **THEN** D starts no loop, and D's open `wait` item names that loop's id, the outcome `failed` and its end time

### Requirement: `coding-loop/FR-272` - a loop idle with work opens one stall item and says so once

The watch SHALL treat a tick as stalled when all of these hold: nothing
started and nothing was planned; at least one change waits; no loop is live; and the last loop start, loop end or opening of
a waiting item is at least `loop: [health: [stall_minutes:]]` old
(default 30). A loop stays live while its unit is active or its owner process
answers. A unit that `systemctl` reads with a non-zero exit, or cannot
read, SHALL NOT count as alive; `coding-loop/FR-273` treats it as a
failed unit.

On a stalled tick, the watch SHALL keep one open item of kind `stall`
addressed to the orchestrator. The item SHALL list each waiting change
with its reason, and the red base when `coding-loop/FR-274` reports one.
When it opens the item, it SHALL run `on_wait` once and write one line
beginning `warning:` to its standard error. A later stalled tick SHALL
NOT open a second item, run `on_wait` again or repeat the line. On the
first tick that is not stalled, the watch SHALL close the item. With
`stall_minutes: nil` it SHALL open no stall item.

#### Scenario: no item before the threshold, one after {#coding-loop/FR-272/S1}
- **GIVEN** an approved change waiting on a draft dependency, no live loop, the last loop start 29 minutes ago and its waiting item opened then, and `stall_minutes: 30`
- **WHEN** the watch ticks, and ticks again two minutes later
- **THEN** the first tick opens no `stall` item, and the second opens one that names the change and its reason, runs `on_wait` once and writes one `warning:` line

#### Scenario: later ticks repeat nothing {#coding-loop/FR-272/S2}
- **GIVEN** an open `stall` item and the same waiting changes
- **WHEN** the watch ticks three more times
- **THEN** one `stall` item stays open, `on_wait` ran once in all, and the `warning:` line was written once

#### Scenario: the item closes when work moves {#coding-loop/FR-272/S3}
- **GIVEN** an open `stall` item
- **WHEN** the blocker clears and the next tick starts a loop
- **THEN** the `stall` item is closed

#### Scenario: an unreadable unit is not alive {#coding-loop/FR-272/S4}
- **GIVEN** a live code loop of change C owned by a unit, and a `systemctl` that exits 1 for it
- **WHEN** the watch ticks
- **THEN** the loop is `failed`, its `orphaned` event reads the result as `unavailable`, and the claim on C is released

#### Scenario: a long gate in a live unit is not a stall {#coding-loop/FR-272/S5}
- **GIVEN** one live loop whose unit `systemctl` reads as `active`, which has recorded no event for two hours, and waiting changes
- **WHEN** the watch ticks
- **THEN** no `stall` item opens

### Requirement: `coding-loop/FR-273` - a failed loop unit is released, retried, then parked with its log tail

When the unit of a live code loop is no longer active and the loop
recorded no `loop_ended`, the watch SHALL do four things:
- record the unit's result, its main exit status and the last
  `loop: [health: [tail_lines:]]` lines of its journal (default 40) on
  the loop's `orphaned` event, or `unavailable` with the error when a
  read fails;
- finish the loop `failed`;
- release the watch's claim on each of the loop's changes;
- start the change again from its branch, up to
  `loop: [health: [unit_retries:]]` times (default 1).

When the retries are used up, the watch SHALL start the change no more.
It SHALL open one item addressed to the orchestrator that names the
change, the unit, the result and the tail, and that gives the command to
continue the change by hand, and it SHALL run `on_wait` once for that
item. A loop whose owner is a process keeps the limit of
`coding-loop/FR-015`.

#### Scenario: a first failure is recorded, released and retried {#coding-loop/FR-273/S1}
- **GIVEN** a live code loop of change C whose unit `systemctl` reads as `failed` with result `exit-code`, a journal whose last line is `** (RuntimeError) boom`, and `unit_retries: 1`
- **WHEN** the watch ticks
- **THEN** the loop is `failed`, its `orphaned` event holds the result and a tail that ends in `** (RuntimeError) boom`, the claim on C is released, and a new loop of C starts from the failed loop's branch

#### Scenario: a second failure parks the change {#coding-loop/FR-273/S2}
- **GIVEN** change C whose two code loops both ended through failed units, and `unit_retries: 1`
- **WHEN** the watch ticks twice
- **THEN** no loop of C starts, one item for the orchestrator names C, the unit and the tail, and `on_wait` ran once

#### Scenario: an unreadable journal still parks {#coding-loop/FR-273/S3}
- **GIVEN** a failed unit and a `journalctl` that exits 1
- **WHEN** the watch ticks
- **THEN** the `orphaned` event's tail reads `unavailable` with the error, and the loop is released as in S1

### Requirement: `coding-loop/FR-274` - a base red past a threshold opens an item

On the first tick that finds the red marker of `coding-loop/FR-238`
after a green one, the watch SHALL record a `base_red` event with the
marker's sha and reason. On the first tick that finds no marker after a
`base_red`, it SHALL record a `base_green` event. While the base has
been red for `loop: [health: [red_minutes:]]` or longer (default 120),
counted from that `base_red`, the watch SHALL keep one open item
addressed to the orchestrator. The item SHALL name the sha, the time the
base turned red, the marker's reason, and how many commits `green` is
behind the base when `green` exists. The watch SHALL run `on_wait` once
when it opens the item, and SHALL close the item on `base_green`. With
`red_minutes: nil` it SHALL open no item; the events stay.

#### Scenario: red under the threshold opens nothing {#coding-loop/FR-274/S1}
- **GIVEN** a mirror marker `abc123\tlog /srv/x.log` first seen 60 minutes ago, and `red_minutes: 120`
- **WHEN** the watch ticks
- **THEN** one `base_red` event exists and no red base item is open

#### Scenario: red past the threshold opens one item {#coding-loop/FR-274/S2}
- **GIVEN** the same marker first seen 121 minutes ago
- **WHEN** the watch ticks twice
- **THEN** one item names `abc123`, the time the base turned red and `/srv/x.log`, and `on_wait` ran once

#### Scenario: green closes it {#coding-loop/FR-274/S3}
- **GIVEN** an open red base item
- **WHEN** the marker is removed and the watch ticks
- **THEN** a `base_green` event is recorded and the item is closed

### Requirement: `coding-loop/FR-275` - `metrics` prints the loop's autonomy per day

`mix lagrange.loop metrics [--days N] [--json]` SHALL print one row per
UTC day for the last N days (default 7) and a total row. Each row SHALL
show:
- the hours idle with work: the time `stall` items covered, counted from
  each item's `since`;
- the hours of red base: from each `base_red` to the next `base_green`,
  or to now;
- the failed units;
- the distinct parked changes;
- the manual interventions.

A period that crosses midnight SHALL be split between the two days. The
commands `answer`, `release --force`, `pause`, `resume`, and `run`
without `--loop` SHALL each record one `intervention` event with the
command. A day with no interventions, no stall time and no failed unit
SHALL be marked `unattended`. `--json` SHALL print the same rows as a
list of maps.

#### Scenario: a day's figures {#coding-loop/FR-275/S1}
- **GIVEN** on one day a `stall` item that covered 02:00 to 05:30, a `base_red` at 22:00 with no `base_green` and the clock at 23:00, one `orphaned` event with a unit, and one `intervention` event
- **WHEN** `metrics --days 1 --json` runs
- **THEN** the day shows 3.5 idle hours, 1.0 red hours, 1 failed unit, 1 intervention, and is not `unattended`

#### Scenario: a period over midnight is split {#coding-loop/FR-275/S2}
- **GIVEN** a `stall` item that covered 23:00 to 01:00 of the next day
- **WHEN** `metrics --days 2` runs
- **THEN** each of the two days shows 1.0 idle hour

#### Scenario: a manual command counts {#coding-loop/FR-275/S3}
- **WHEN** `mix lagrange.loop resume` runs
- **THEN** one `intervention` event with the command `resume` is recorded, and that day is not `unattended`

### Requirement: `coding-loop/FR-256` — one command lands branches and pushes the green tree

`mix lagrange.ship BRANCH... [--name NAME] [--log PATH]` SHALL run the
landing of `coding-loop/FR-249` with the same arguments and, only when it
passes, fetch `origin` in the land tree, check that `origin/main` is an
ancestor of the tree's head, push `HEAD:main` with ssh keepalives, and
check with `git ls-remote` that origin's `main` is the tree's head. With
`--log`, it SHALL then append one tab-separated row to PATH naming the
date, the pushed sha, the branches and a command that undoes the push.
The first failing step SHALL stop it with the step and its fix, and
nothing SHALL be pushed unless every step before the push passed.

#### Scenario: a red land pushes nothing {#coding-loop/FR-256/S1}
- **WHEN** `mix precommit` fails in the land tree
- **THEN** the command fails naming `mix precommit`, origin's `main` is unchanged and PATH gains no row

#### Scenario: a green land is pushed and logged {#coding-loop/FR-256/S2}
- **WHEN** `mix lagrange.ship lane/one lane/two --log PATH` runs and every step passes
- **THEN** origin's `main` is the land tree's head, and PATH gains one row with `push main <sha>`, both branches and a command that restores the previous `main`'s content

#### Scenario: main moved after the land {#coding-loop/FR-256/S3}
- **WHEN** origin's `main` gains a commit the land tree lacks after the landing passed
- **THEN** the command fails naming `origin/main moved` and its fix, origin's `main` stays where it moved, and PATH gains no row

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

### Requirement: `coding-loop/FR-258` — one table shows the lane worktrees

`mix lagrange.lanes` SHALL print one row per worktree under the lanes
root beside the main checkout, with its directory, its branch, its
commits ahead of the local `origin/main`, whether `origin/main` holds it,
the age of its last commit, its count of uncommitted files, and each
OpenSpec change it touches with that change's `status`. It SHALL fetch
nothing and change no ref, index or file.

#### Scenario: the table rows {#coding-loop/FR-258/S1}
- **WHEN** one lane has a committed draft change, an uncommitted approved change and an untracked file, a second lane equals `main`, and a third worktree lies outside the lanes root
- **THEN** the first row shows 1 ahead, not merged, 2 uncommitted files and both changes with their status, the second shows 0 ahead and merged with no change, and the third worktree has no row

### Requirement: `coding-loop/FR-321` - the turn limit follows memory and counts the whole host

When no turn limit is set, the default limit SHALL be the smaller of the
online cores and the memory runs may hold divided by `run_memory` of the host
profile (default 2 GB), and at least 1. The memory runs may hold SHALL be the
`MemoryMax` of `lagrange-runs.slice` when the user manager gives one in bytes,
else the host's total memory. The runs in flight SHALL be counted over every
loop run unit of the owner on the host, so two watches share one limit.

#### Scenario: memory binds {#coding-loop/FR-321/S1}
- **GIVEN** 16 cores, 32 GB and `run_memory` 4 GB with no limit set
- **WHEN** the default limit is read
- **THEN** it is 8

#### Scenario: two watches share the limit {#coding-loop/FR-321/S2}
- **GIVEN** a limit of 4 and 3 live run units of another watch's repository
- **WHEN** this watch ticks with room for many starts
- **THEN** it starts one run

#### Scenario: the run slice binds {#coding-loop/FR-321/S3}
- **GIVEN** 16 cores, 32 GB, a `lagrange-runs.slice` `MemoryMax` of 14 GB and the default `run_memory`, with no limit set
- **WHEN** the default limit is read
- **THEN** it is 7

### Requirement: `coding-loop/FR-322` - a killed unit is recorded

When a watch finds its own unit or a run unit ended by the OOM killer, it
SHALL record one `oom_killed` event per kill and keep one open inbox item for
the orchestrator naming the unit. `Status.health_metrics/3` SHALL count these
events per day, and a day with one SHALL NOT read `unattended`.

#### Scenario: a kill shows in the metrics {#coding-loop/FR-322/S1}
- **GIVEN** a run unit whose result is `oom-kill`
- **WHEN** the watch ticks and `metrics --days 1` runs
- **THEN** one open inbox item names the unit and the day counts 1 `oom_killed` and is not `unattended`

#### Scenario: the watch's own kill is recorded once {#coding-loop/FR-322/S2}
- **GIVEN** the journal of the watch's own unit records that it failed with result `oom-kill`
- **WHEN** the restarted watch ticks twice
- **THEN** there is one `oom_killed` event and one open inbox item naming the watch's unit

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

### Requirement: `coding-loop/FR-349` - changes share a line by the affinity of their app sets

The watch SHALL put startable changes in one line of `coding-loop/FR-038`
when each change's app set and the app set of the line's first change
have a Jaccard index of at least `loop: [line_affinity:]` (default 0.5),
in place of equal app sets; the lock test and `line_tasks` of
`coding-loop/FR-038` SHALL hold unchanged. A dependent change SHALL join a
line under the same test against the line's first change, and its open
dependencies SHALL all be earlier changes of the line, as
`coding-loop/FR-038` states. A change whose contract names no app SHALL
run in a line of its own. Config load SHALL refuse a `line_affinity`
outside the range above 0 to 1, naming the setting and the value.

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

### Requirement: `coding-loop/FR-283` - an answer to an overflow starts a new session

An answer other than `rewrite:` to a parked task whose ask starts with
`overflow:` SHALL start a new session with the continue prompt, the
handoff and the answer, and SHALL NOT resume the session that overflowed.

#### Scenario: continue after an overflow {#coding-loop/FR-283/S1}
- **GIVEN** a task parked on `overflow: choose continue, split or rewrite`
- **WHEN** a person answers `continue`
- **THEN** the next turn resumes no session and its prompt holds the earlier session's partial note and the answer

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

### Requirement: `coding-loop/FR-286` - runs waiting on the same ask alert once

When three or more runs of a change wait on the same ask, ids and
numbers aside, the watch SHALL open one alert and SHALL place the hold
`change:<id>`. A usage-limit refusal repeated past its reset SHALL keep
one open item per change.

#### Scenario: three runs on one ask {#coding-loop/FR-286/S1}
- **GIVEN** three parked runs of change C whose asks differ only in their run ids
- **WHEN** the watch ticks twice
- **THEN** one alert names the ask and the three runs, and the hold `change:C` stands

#### Scenario: a repeated limit fault {#coding-loop/FR-286/S2}
- **GIVEN** a usage-limit refusal repeated past its reset twice for change C
- **WHEN** the loop records both
- **THEN** one open item names the fault

### Requirement: `coding-loop/FR-287` - a restarted unit resumes the task's session

The runner SHALL record each turn's session on its running task run,
and a start of the same task in the same loop SHALL resume that session.

#### Scenario: exit 75 after a turn {#coding-loop/FR-287/S1}
- **GIVEN** a task whose first turn ran in session S and whose check then exits 75
- **WHEN** the loop starts again
- **THEN** the task's next turn resumes S

### Requirement: `coding-loop/FR-288` - the finish rehearses once per tree

The finish SHALL NOT run a rehearsal turn when the change's
`rehearsal.txt` records outcome `converged` for the current
`packages/lagrange_loop/lib` tree.

#### Scenario: a rehearsal already recorded {#coding-loop/FR-288/S1}
- **GIVEN** a change whose `rehearsal.txt` records the current lib tree and the finish gate asks for a rehearsal
- **WHEN** the finish grades the change
- **THEN** no rehearsal turn runs

### Requirement: `coding-loop/FR-289` - a task whose check already passes is told so

When a task's start check passes with nothing failing, the task's first
prompt SHALL say that the check already passes and ask the coder to
prove the task done by its verify step, or name what is still missing,
before changing code.

#### Scenario: a passing start check {#coding-loop/FR-289/S1}
- **GIVEN** a task whose start check passes with no findings
- **WHEN** the runner starts the task
- **THEN** the first prompt says the check already passes and asks for the proof or the missing part

### Requirement: `coding-loop/FR-290` - a loop diffs against the commit its worktree was cut from

The runner SHALL grade, hand off and review a branch against the fork
point of the branch and the start point the worktree was cut from, and
SHALL NOT diff against the base branch's name, which a host's checkout
may hold at an older commit.

#### Scenario: a local base older than the start point {#coding-loop/FR-290/S1}
- **GIVEN** a repository whose local `main` lags `origin/green` by a commit that adds `lib/other.ex`, and the plan worktree cut from `origin/green`
- **WHEN** the plan run checks its plan of change C
- **THEN** no finding names `lib/other.ex` and the plan converges

### Requirement: `coding-loop/FR-387` - a loop process holds the few loop-database connections its role needs

A loop process SHALL start the loop database's repository with a pool
sized for its role, whatever pool the repository's library defaults
to: two connections for a loop run, four for the watch and two for
any other `mix lagrange.loop` command.

#### Scenario: a loop run holds two connections {#coding-loop/FR-387/S1}
- **GIVEN** a `mix lagrange.loop run <change> --loop <id>` process
- **WHEN** six of its queries wait on the loop database at once
- **THEN** two backends answer them, and the cluster lists two sessions under its name

#### Scenario: the watch holds four and a one-off command two {#coding-loop/FR-387/S2}
- **GIVEN** a `mix lagrange.loop watch` process and a `mix lagrange.loop status` process
- **WHEN** six queries of each wait on the loop database at once
- **THEN** four backends answer the watch's and two the command's

### Requirement: `coding-loop/FR-388` - a loop process names itself to the database

Every session a loop process opens on the loop database SHALL carry
an `application_name` that names its holder:
`lagrange-loop:run:<loop>:<first change>` for a run,
`lagrange-loop:watch:<repository>` for the watch and
`lagrange-loop:<command>:<repository>` for any other command, cut to
the 63 bytes PostgreSQL keeps.

#### Scenario: each holder is named {#coding-loop/FR-388/S1}
- **GIVEN** a run of loop `04748f36` on changes `close-the-gap` and `and-another`, the watch and `mix lagrange.loop gc`, in a checkout named `<repository>`
- **WHEN** each reads its own `application_name`
- **THEN** they read `lagrange-loop:run:04748f36:close-the-gap`, `lagrange-loop:watch:<repository>` and `lagrange-loop:gc:<repository>`, and a run on a change name too long for 63 bytes reads the first 63 bytes of its name and still connects

### Requirement: `coding-loop/FR-398` - the staging deploy builds and installs a release

When `loop: [staging: [release: [row: ROW, dir: DIR]]]` is set, the staging
deploy of `coding-loop/FR-045` SHALL run, in the clean scratch worktree at H
with `GATEHOUSE_ACTOR=runner` and the `env:` pairs of the setting, the
`build:` argv (default `mix release --overwrite`), then `sudo -n
/usr/local/sbin/lagrange-serve ROW DIR` with DIR resolved in that worktree,
in place of `mix host.deploy --host HOST --json`. Every other rule of
`coding-loop/FR-045` SHALL hold, and the annotated tag SHALL carry the digest
H.

#### Scenario: the loop builds and installs without a product script {#coding-loop/FR-398/S1}

- GIVEN `staging: [host: "dev", release: [row: "app", dir: "_build/prod/rel/app", env: [{"MIX_ENV", "prod"}]]]` and a stable head H
- WHEN the watch deploys
- THEN the build runs at H with `MIX_ENV=prod`, then `lagrange-serve app` runs on the absolute release path inside the worktree, `refs/deploy/staging` moves to H and the tag says `digest: H`

#### Scenario: a custom build argv replaces the default {#coding-loop/FR-398/S2}

- GIVEN the config of S1 with `build: ["mix", "do", "deps.get", "+", "release"]`
- WHEN the watch deploys
- THEN that argv runs in place of `mix release --overwrite`

### Requirement: `coding-loop/FR-399` - a failed build or install holds staging without a rollback

A build that exits non-zero SHALL fail the deploy before `lagrange-serve`
runs. A `lagrange-serve` that exits non-zero SHALL fail the deploy. Either
failure SHALL set the hold `staging` (`coding-loop/FR-046`) with the failing
step's name and last lines, SHALL leave `refs/deploy/staging` unchanged and
SHALL NOT run `mix host.rollback`, because `lagrange-serve` swaps the previous
release back on a failed probe (`deployment/FR-346`).

#### Scenario: a failing build never installs {#coding-loop/FR-399/S1}

- GIVEN the config of `coding-loop/FR-398/S1` and a build that exits 1
- WHEN the watch deploys
- THEN `lagrange-serve` is not run, the hold `staging` is set naming the build step and the ref stays

#### Scenario: a failing install holds without a rollback {#coding-loop/FR-399/S2}

- GIVEN the config of `coding-loop/FR-398/S1` and a `lagrange-serve` that exits 1
- WHEN the watch deploys
- THEN no rollback runs, the hold `staging` is set naming the serve step and the ref stays

### Requirement: `coding-loop/FR-400` - the release setting refuses what cannot deploy

`Lagrange.Loop.Config` SHALL raise an `ArgumentError` naming the key for a
`staging: [release:]` that is set together with `deploy:`, lacks `row:` or
`dir:`, has a `row:` that is not a lowercase account name (letters, digits and
`-`, starting with a letter), has a `dir:` that is absolute or contains `..`,
or has a `build:` or `env:` of the wrong shape.

#### Scenario: release and deploy together are refused {#coding-loop/FR-400/S1}

- GIVEN `staging: [release: [row: "app", dir: "rel"], deploy: ["true"]]`
- WHEN the loop config is validated
- THEN it raises naming both keys

#### Scenario: a dir leaving the worktree is refused {#coding-loop/FR-400/S2}

- GIVEN `staging: [release: [row: "app", dir: "../rel"]]` or an absolute `dir:`
- WHEN the loop config is validated
- THEN it raises naming `dir:`

### Requirement: `coding-loop/FR-268` - a local base follows its upstream

When the loop fetches its base and the base is a local branch with an
upstream, the loop SHALL fetch the upstream's remote and SHALL move the
branch to the upstream's commit only by a fast-forward: by a fast-forward
merge when the checkout is on that branch and its tracked tree is clean,
and by a fast-forward of the ref when no checkout is on that branch. The
loop SHALL NOT reset the branch or merge a commit that is not a
fast-forward. When the branch and its upstream have diverged, the loop
SHALL leave the branch where it is and print one line naming the branch's
commit and the upstream's commit. A base written `remote/branch` SHALL
keep being fetched from that remote.

#### Scenario: a base behind its upstream is fast-forwarded {#coding-loop/FR-268/S1}
- **GIVEN** a loop checkout on a clean `main` whose upstream gained a commit on the remote
- **WHEN** the loop fetches its base `main`
- **THEN** `main` and the working tree are at the remote's commit

#### Scenario: a base equal to its upstream is left alone {#coding-loop/FR-268/S2}
- **GIVEN** a loop checkout on `main` at its upstream's commit
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and nothing is printed

#### Scenario: a diverged base is kept and named {#coding-loop/FR-268/S3}
- **GIVEN** a `main` with a local commit its upstream lacks, and an upstream with a commit `main` lacks
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its local commit, and one printed line names both commits

#### Scenario: a dirty checkout is not merged {#coding-loop/FR-268/S4}
- **GIVEN** a loop checkout on `main` behind its upstream with a tracked file changed
- **WHEN** the loop fetches its base `main`
- **THEN** `main` keeps its commit and the changed file keeps its content

#### Scenario: a base not checked out is fast-forwarded as a ref {#coding-loop/FR-268/S5}
- **GIVEN** a checkout with `HEAD` detached and a `main` behind its upstream
- **WHEN** the loop fetches its base `main`
- **THEN** `main` names the upstream's commit and `HEAD` is where it was

### Requirement: `coding-loop/FR-360` - the rehearsal step's scope comes from its arguments

The `loop.rehearsal` step SHALL take its scope only from its arguments,
`--scope all` or `--scope touched` (the default), and the prepush and landing
step lists SHALL pass `--scope all`. The step run alone with the same
arguments on the same tree SHALL judge the same changes and reach the same
verdict as inside the gate, whatever the environment holds.

#### Scenario: alone and inside prepush {#coding-loop/FR-360/S1}
- **GIVEN** a tree where 37 open changes hold a rehearsal of an older loop tree and the diff changes `runner.ex`
- **WHEN** `mix gatehouse.step loop.rehearsal --scope all` runs alone, and then `mix prepush` runs
- **THEN** both refuse the same 37 changes

#### Scenario: the environment does not switch scope {#coding-loop/FR-360/S2}
- **GIVEN** `LAGRANGE_PREPUSH=1` in the environment and no `--scope` argument
- **WHEN** the step runs
- **THEN** it judges the touched changes only, and its line says scope `touched`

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

### Requirement: `coding-loop/FR-380` - a product declares which shipped skills its loop sessions get

The loop role SHALL install the shipped skills named under `skills:
[only:]` of the project's `.gatehouse.exs`, and every shipped skill when
the key is absent. A name that is not a shipped skill SHALL be refused
before anything is written. An install SHALL treat each row of its
record under the run's agents' folders and MCP files that is not a
target of the run as stale: it SHALL remove the file or entry when it
matches the row and drop the row, report an edited one and keep it, and
drop a row whose file is gone. `--check` SHALL name each stale row as
`stale`, SHALL NOT name a skill the product does not declare as
missing, and SHALL write nothing.

#### Scenario: only the declared skills are installed {#coding-loop/FR-380/S1}
- **GIVEN** a project whose `.gatehouse.exs` holds `skills: [only: ["lagrange-lane-protocol"]]`
- **WHEN** the command runs with `--agents claude`
- **THEN** `.claude/skills/` holds only `lagrange-lane-protocol`, every record row is under it, and `--check` names nothing and exits zero

#### Scenario: a skill no longer declared is removed {#coding-loop/FR-380/S2}
- **GIVEN** an install of every shipped skill, then `lagrange-reviewer`'s `SKILL.md` edited, `lagrange-orchestrator`'s folder deleted with its rows kept, and the declaration narrowed to `lagrange-lane-protocol`
- **WHEN** the command runs
- **THEN** the reviewer's unedited files are gone, its edited `SKILL.md` remains and is reported edited, no row names `lagrange-orchestrator`, and the command exits non-zero

#### Scenario: check tells a stale row from a missing file {#coding-loop/FR-380/S3}
- **GIVEN** the declaration of S1, an install, a deleted `lagrange-lane-protocol/SKILL.md`, and a row for `lagrange-orchestrator/SKILL.md` added to the record by hand
- **WHEN** `--check` runs
- **THEN** it names the lane protocol's `SKILL.md` as missing and the orchestrator's row as stale, and names no other `lagrange-orchestrator` or `lagrange-reviewer` file

#### Scenario: an unknown name is refused {#coding-loop/FR-380/S4}
- **GIVEN** a declaration naming `lagrange-lane-protocl`
- **WHEN** the command runs
- **THEN** it raises naming `lagrange-lane-protocl` and the shipped names, and writes nothing

### Requirement: `coding-loop/FR-383` - an operator installs the remaining skills as local-only files

`--role operator` SHALL install the shipped skills the product does not
declare and the MCP entries of `coding-loop/FR-131`, SHALL record them
in `.gatehouse/skills.local.json`, and in a git checkout SHALL keep a
marked block in the file `git rev-parse --git-path info/exclude` names
that lists each skill folder, MCP file and that record it owns, removing
the block with its last row. It SHALL NOT write `.gitignore`. A target
git tracks SHALL be left and reported as `tracked`. `--check` SHALL also
name each recorded path the block does not list as `unexcluded`. A target
that exists without a row but that the other role's record holds with
the same SHA-256 SHALL be adopted, not reported; removing a row the other
role's record also holds SHALL keep the file.

#### Scenario: the operator's files stay out of git {#coding-loop/FR-383/S1}
- **GIVEN** a git checkout with a loadable loop module, the declaration `skills: [only: ["lagrange-lane-protocol"]]` and a committed loop-role install
- **WHEN** the command runs with `--role operator --agents claude,codex`
- **THEN** `.claude/skills/lagrange-orchestrator/SKILL.md`, `.agents/skills/lagrange-reviewer/SKILL.md`, `.mcp.json` and `.codex/config.toml` exist, `.gatehouse/skills.local.json` records them, `.gatehouse/skills.json` is unchanged, `.gitignore` does not exist, and `git status --porcelain` prints nothing

#### Scenario: check and uninstall work on the operator's files {#coding-loop/FR-383/S2}
- **GIVEN** the install of S1, then one operator file edited and the exclude block's `.mcp.json` line deleted
- **WHEN** `--check` runs with the same role and agents, then `--uninstall`
- **THEN** check names the file as edited and `/.mcp.json` as unexcluded; uninstall keeps the edited file, removes every other operator file and the MCP entries, and leaves the loop-role files and `.gatehouse/skills.json` unchanged

#### Scenario: a tracked target is left {#coding-loop/FR-383/S3}
- **GIVEN** S1's checkout where `.mcp.json` is committed holding another server
- **WHEN** the command runs with `--role operator --agents claude`
- **THEN** `.mcp.json` is unchanged, it is reported as tracked, the skills are written, and the command exits non-zero

#### Scenario: a skill moves between roles {#coding-loop/FR-383/S4}
- **GIVEN** a loop-role install of every shipped skill, then the declaration narrowed to `lagrange-lane-protocol`
- **WHEN** the operator install runs, then the loop-role install
- **THEN** the operator install reports nothing for `lagrange-orchestrator` and records it locally, and after the loop-role install `.claude/skills/lagrange-orchestrator/SKILL.md` still exists and `.gatehouse/skills.json` has no row for it

### Requirement: `coding-loop/FR-320` - the staging gate prepares its scratch worktree and records no verdict for a run that graded nothing

Before `prepush` runs in the scratch worktree of `coding-loop/FR-045`, the
runner SHALL prepare that worktree as it prepares a loop worktree: the
product's `assets/node_modules`, then `mix deps.get`, `mix compile` and
`mix gatehouse.githooks` under `MIX_ENV=test`. When the preparation fails,
or the `prepush` run names no failing step (it ended before any step ran, or
ended `environment` per `testing/FR-1059`), the runner SHALL record no
verdict for the head's tree, SHALL record a `staging_not_graded` event with
the commit and the reason, and the watch SHALL wait with that reason, naming
the failed command and its output's last line. The next try of the same head
SHALL come no sooner than 5 minutes after the last one, doubling with each
further try up to 60 minutes. Such a wait SHALL set no hold and open no
inbox item.

#### Scenario: a fresh scratch worktree is prepared {#coding-loop/FR-320/S1}
- **GIVEN** a head with no `prepush` verdict and no scratch worktree, and a gate that fails before any step when `deps/` is absent
- **WHEN** the watch reads the base
- **THEN** `mix deps.get`, `mix compile` and `mix gatehouse.githooks` run under `MIX_ENV=test` in the scratch worktree before the gate, the `ok` verdict is recorded and the head deploys

#### Scenario: a failed preparation {#coding-loop/FR-320/S2}
- **GIVEN** a head with no `prepush` verdict and a `mix deps.get` that exits 1
- **WHEN** the watch reads the base, then again a minute later, then six minutes after the first read
- **THEN** the first read waits naming `mix deps.get` and its last line with no verdict, hold or item; the second runs nothing and names the next try; the third prepares, grades and deploys

#### Scenario: a gate run that ends before any step {#coding-loop/FR-320/S3}
- **GIVEN** a prepared scratch worktree whose gate exits 1 printing no step
- **WHEN** the watch reads the base
- **THEN** no verdict is recorded and the wait names "before any step" and the gate's last line

### Requirement: `coding-loop/FR-252` - the finish rehearses a loop change itself

When the finish gate of a converged change, or the gate of its
landing, fails with `loop.rehearsal` (`coding-loop/FR-246`) naming only
that change as its one failing step, the finish SHALL rehearse the
change on its worktree as `mix lagrange.loop rehearse` does, SHALL
commit the `rehearsal.txt` it writes on the change's loop branch, and
SHALL run the gate again. A rehearsal that does not converge SHALL
replace the step's finding with one that carries the rehearsal's
outcome. A repair task SHALL NOT carry a `loop.rehearsal` finding for
the change it repairs.

#### Scenario: a converged rehearsal is committed and the change lands {#coding-loop/FR-252/S1}
- **GIVEN** a change whose task edits `packages/lagrange_loop/lib/` and a finish gate that fails `loop.rehearsal` for it until its `rehearsal.txt` exists
- **WHEN** the loop finishes the change and the rehearsal's turn converges
- **THEN** a commit `CHANGE: rehearsal` holding `rehearsal.txt` lands with the change, the reviewer runs, and no repair task opens

#### Scenario: a rehearsal that does not converge goes to a repair with its outcome {#coding-loop/FR-252/S2}
- **GIVEN** the change of S1 whose landing's gate fails `loop.rehearsal` for it
- **WHEN** the finish rehearses it and the rehearsal's turn ends blocked
- **THEN** repair task `finish-1` opens, its prompt holds the rehearsal's outcome and not the `loop.rehearsal` finding, and nothing lands

### Requirement: `coding-loop/FR-351` - one rehearsal turn serves every change on one lib tree

`mix lagrange.loop rehearse` SHALL accept several changes, and `--stale`
for every open change whose `rehearsal.txt` records another
`packages/lagrange_loop/lib` tree, and SHALL run one rehearsal turn for
all of them. When the turn converges it SHALL write the same record
(`coding-loop/FR-246`) into the `rehearsal.txt` of each named change;
when it does not, it SHALL write none and SHALL exit non-zero naming each
change. `mix lagrange.land` SHALL rehearse its pending changes through
one such run and SHALL commit their records in one commit.

#### Scenario: three stale changes, one turn {#coding-loop/FR-351/S1}
- **GIVEN** a checkout with three open changes whose `rehearsal.txt` names an older lib tree and a fake agent that converges
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** the agent is started once and all three records name the current lib tree with outcome `converged`

#### Scenario: a turn that does not converge {#coding-loop/FR-351/S2}
- **GIVEN** the checkout of S1 and a fake agent whose turn fails
- **WHEN** `mix lagrange.loop rehearse --stale` runs
- **THEN** it exits non-zero naming the three changes and no `rehearsal.txt` changes

#### Scenario: the land commits once {#coding-loop/FR-351/S3}
- **GIVEN** a land tree with two pending rehearsals and a fake agent that converges
- **WHEN** the land's rehearsal phase runs
- **THEN** the agent is started once and one commit holds both records

### Requirement: `coding-loop/FR-386` - the preflight extract resolves links that point inside the repository

The extract of `coding-loop/FR-315` SHALL hold, from the same commit, the
target of every symbolic link under `openspec/` that points inside the
repository, so that a change validates in the extract as it does in a full
checkout. A link whose target lies outside the repository SHALL NOT be
followed. A refusal from `openspec validate --strict` SHALL carry its first
finding on its first line, after "fails openspec validate --strict:".

#### Scenario: a schema behind a link validates {#coding-loop/FR-386/S1}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a schema directory elsewhere in the repository, and a change that uses a schema from it
- **WHEN** the preflight runs for the change with the real `openspec` validation
- **THEN** it returns no reason

#### Scenario: a link outside the repository is not followed {#coding-loop/FR-386/S2}
- **GIVEN** a base commit whose `openspec/schemas` is a link to a path outside the repository
- **WHEN** the preflight builds its extract
- **THEN** nothing outside the repository is copied into the extract

#### Scenario: the first finding is on the first line {#coding-loop/FR-386/S3}
- **GIVEN** a change that fails validation with a finding
- **WHEN** the preflight refuses it
- **THEN** the reason's first line holds "fails openspec validate --strict:" followed by the first finding

### Requirement: `coding-loop/FR-309` - the staging deploy runs the product's command

When `loop: [staging: [deploy: ARGV]]` is set, the staging deploy of
`coding-loop/FR-045` SHALL run ARGV in the clean scratch worktree at H with
`GATEHOUSE_ACTOR=runner` in place of `mix host.deploy --host HOST --json`, and
every other rule of `coding-loop/FR-045` SHALL hold. Exit 0 SHALL count as a
deployed release; any other exit SHALL fail the deploy without a rollback and
set the hold `staging` (`coding-loop/FR-046`). The tag SHALL carry the digest
from the command's last output line when it reads `digest VALUE`, else
`digest: none`.

#### Scenario: the product's command deploys {#coding-loop/FR-309/S1}

- GIVEN `staging: [host: "dev", deploy: ["sh", "scripts/staging-deploy.sh"]]` and a stable head H
- WHEN the watch deploys
- THEN the script runs at H in a clean worktree, `refs/deploy/staging` moves to H and the tag says `digest: none`

#### Scenario: a failing command holds staging without rollback {#coding-loop/FR-309/S2}

- GIVEN the config of S1 and a script that exits 1
- WHEN the watch deploys
- THEN no rollback runs, the hold `staging` is set and the ref stays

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

### Requirement: `coding-loop/FR-280` - the watch plans a change once while its plan run waits on an answer

The watch SHALL NOT start a plan run for a change that has a plan run
parked on an answer. It SHALL list the change as waiting, with a reason
that names the parked run and the command that answers it.

#### Scenario: a parked plan run {#coding-loop/FR-280/S1}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run parked
- **WHEN** the watch ticks twice
- **THEN** neither tick plans the change, and its waiting reason names the parked run

### Requirement: `coding-loop/FR-045` - the loop deploys a stable base to staging

When `loop: [staging: [host:]]` names a host from the product's host
inventory, the watch SHALL deploy the base head H to that host when H is
stable: the `prepush` gate passed on H's tree, read from the verdict
record keyed by tree hash (`testing/FR-1034`, written at landing by
`coding-loop/FR-032`), or run in a scratch worktree at H when the record
holds no `prepush` verdict for that tree, its verdict then written to
the same record; no hold on the base and no
revert started and not yet landed (`coding-loop/FR-044`); no landing in
progress; at least one change landed since the commit
`refs/deploy/staging` names, or that ref absent; and no landing within
the last `quiet_minutes` (default 30). The deploy SHALL run `mix
host.deploy --host HOST --json` with `GATEHOUSE_ACTOR=runner` in a clean
scratch worktree checked out at H, then each command of `smoke:`
(default none) in order. When both pass, the runner SHALL move
`refs/deploy/staging` to H and create an annotated tag
`staging-YYYY-MM-DD-N` (N counting that day's staging deploys from 1)
on H whose message holds H, the release's content digest, the changes
landed since the previous staging deploy and each smoke command's exit.
The ref and the tag SHALL be pushed only when `push: true`. With no
`host:` the watch SHALL deploy nothing. `mix lagrange.loop deploy
--staging` and the loop's MCP tool `deploy` SHALL run the same deploy
out of turn, for the person or under `--by orchestrator`
(`coding-loop/FR-009`): it SHALL skip only the quiet window, SHALL
refuse, naming the rule, a head that fails any other condition above,
the hold `staging` included (`coding-loop/FR-046`), and the tag's
message SHALL name who called it.

#### Scenario: a quiet green base {#coding-loop/FR-045/S1}
- **GIVEN** `staging: [host: :staging, quiet_minutes: 30]`, a base head H recorded green on `prepush` 31 minutes ago, one change landed since `refs/deploy/staging`, and no loop landing
- **WHEN** the watch reads the base
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, `refs/deploy/staging` names H, and tag `staging-YYYY-MM-DD-1` on H names the digest and the landed change

#### Scenario: a landing inside the quiet window {#coding-loop/FR-045/S2}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** the watch reads the base
- **THEN** no deploy runs, and the watch deploys once 30 minutes have passed since that landing with no new one

#### Scenario: nothing new since the last deploy {#coding-loop/FR-045/S3}
- **GIVEN** `refs/deploy/staging` names the base head
- **WHEN** the watch reads the base
- **THEN** no deploy runs

#### Scenario: a head not graded on prepush {#coding-loop/FR-045/S4}
- **GIVEN** a base head a person pushed, with no recorded landing
- **WHEN** the watch reads the base after the quiet window
- **THEN** `prepush` runs in a scratch worktree at that head before any deploy, and a red `prepush` deploys nothing

#### Scenario: staging off {#coding-loop/FR-045/S5}
- **GIVEN** no `staging: [host:]`
- **WHEN** a change lands and the quiet window passes
- **THEN** no deploy runs and no `staging-` tag exists

#### Scenario: a deploy out of turn {#coding-loop/FR-045/S6}
- **GIVEN** the setup of S1, with the last landing 10 minutes ago
- **WHEN** a chat calls `deploy --staging --by orchestrator`
- **THEN** a scripted `mix host.deploy` receives `--host staging --json` in a clean worktree at H, and the tag on H names the orchestrator as the caller

#### Scenario: out of turn under a hold {#coding-loop/FR-045/S7}
- **GIVEN** the setup of S1 and the hold `staging` set
- **WHEN** a chat calls `deploy --staging`
- **THEN** it is refused naming the hold, and no deploy runs

### Requirement: `coding-loop/FR-046` - a failed staging deploy rolls back and holds deploys

When `mix host.deploy` exits 1, the previous release still serves
(`deployment/FR-026`), and the runner SHALL NOT roll back. When it exits
3, or a smoke command fails, the runner SHALL run `mix host.rollback
--host HOST`. In every failure the runner SHALL leave
`refs/deploy/staging` and the tags unchanged, set a hold named
`staging` (`coding-loop/FR-011`) that stops staging deploys and nothing
else, and open one item for the orchestrator (`coding-loop/FR-054`) with
the commit, the failing step, its output's last lines and the
rollback's result; a staging failure SHALL NOT be an escalation item.
`mix lagrange.loop pause --staging` SHALL set the same hold, and
`resume --staging` SHALL lift it, each for the person or under `--by
orchestrator`.

#### Scenario: a failed smoke {#coding-loop/FR-046/S1}
- **GIVEN** a stable base and a smoke command that fails
- **WHEN** the deploy runs
- **THEN** `mix host.rollback --host staging` runs, `refs/deploy/staging` is unchanged, the hold `staging` is set, the orchestrator's inbox holds one item with the command and its output, `on_wait` did not run, and loops keep running

#### Scenario: a failed cutover {#coding-loop/FR-046/S2}
- **WHEN** a scripted `mix host.deploy` exits 1
- **THEN** no rollback runs, the hold `staging` is set, and the next stable base deploys nothing until `resume --staging`

#### Scenario: the orchestrator lifts the hold {#coding-loop/FR-046/S3}
- **GIVEN** the hold `staging` set by a failed smoke, and a later stable base
- **WHEN** a chat calls `resume --staging --by orchestrator`
- **THEN** the hold is gone, `log` names the orchestrator as the one who lifted it, and the next watch deploys the stable base

### Requirement: `coding-loop/FR-475` - stopping a loop unit ends every process its turns started as a pool user

When a loop unit stops, for any reason and on each restart, the unit SHALL end every process that its turns started under a pool user, and no other process of that user, through the helper and the sudoers rule that start those turns, and a reap that fails SHALL be logged without failing the stop. See design D1.

#### Scenario: a stopped unit leaves nothing of its turns running {#coding-loop/FR-475/S1}
- **WHEN** a loop unit stops while a pool user's process, started by one of its turns, is still running
- **THEN** that process and its descendants are gone when the stop completes

#### Scenario: another loop's processes of the same user stay {#coding-loop/FR-475/S2}
- **WHEN** two loops of one owner run turns as the same pool user and one unit stops
- **THEN** the other loop's processes of that user are still running

#### Scenario: a refused reap does not fail the stop {#coding-loop/FR-475/S3}
- **WHEN** the helper refuses or the pool user does not exist during the reap
- **THEN** the unit still stops, and the log names the pool user and the exit status

#### Scenario: the host grants nothing new {#coding-loop/FR-475/S4}
- **WHEN** the owner's pool sudoers entry and the `lagrange-as` helper are rendered
- **THEN** both are the same as before this requirement, so the reap runs under the existing grant

### Requirement: `coding-loop/FR-412` - a new turn waits while the machine's load is over a bound

Before it takes a turn slot, the loop SHALL read the one-minute load average.
While it exceeds `load_per_core` (default 2.0) times the number of cores, no
new turn SHALL start, and the loop's status SHALL say it is waiting and give
the load and the bound. Running turns SHALL NOT be stopped. When no turn runs,
a turn SHALL start whatever the load. A `nil` `load_per_core` SHALL turn the
check off.

#### Scenario: a turn waits for the load {#coding-loop/FR-412/S1}
- **GIVEN** 4 cores, load 9.5, a free slot, a queued change and one running turn
- **WHEN** the loop ticks
- **THEN** it starts no turn and status says `waiting: load 9.5 over 8`

#### Scenario: the turn starts when the load falls {#coding-loop/FR-412/S2}
- **GIVEN** the state of S1
- **WHEN** the load reads 3.0 on the next tick
- **THEN** the turn starts

#### Scenario: an idle loop is never starved {#coding-loop/FR-412/S3}
- **GIVEN** load 50 on 4 cores and no running turn
- **WHEN** the loop ticks
- **THEN** one turn starts

### Requirement: `coding-loop/FR-413` - a running proof lowers the bound for new turns

While a `prepush.slice` unit is active, the bound of `coding-loop/FR-412` SHALL
be half its value.

#### Scenario: a proof halves the bound {#coding-loop/FR-413/S1}
- **GIVEN** 4 cores, load 5.0, a running turn, a free slot and an active proof unit
- **WHEN** the loop ticks
- **THEN** no turn starts (bound 4), and with no proof unit one starts (bound 8)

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

### Requirement: `coding-loop/FR-516` - the steward's hold and digest belong to the repository, not to a checkout's path

`mix lagrange.loop pause --steward` and `resume --steward` SHALL act on the
repository's name, the base name of its main working tree, whichever
checkout of the repository they run in. The steward's pass SHALL read the
hold by that name, so a pause written from one checkout stops a pass run from
another checkout of the same repository before its next action. The steward's
digest item SHALL be kept and listed by the same name, so `mix lagrange.loop
inbox` run in any checkout of the repository lists it.

#### Scenario: a pause from another checkout {#coding-loop/FR-516/S1}
- **GIVEN** two checkouts of one repository, and `pause --steward` run in the first
- **WHEN** the steward's pass runs from the second with an action queued
- **THEN** the pass takes no action and names who paused it, and `resume --steward` run in the first lets the next pass act

#### Scenario: a digest item seen from another checkout {#coding-loop/FR-516/S2}
- **GIVEN** a steward pass run from the second checkout that escalates one trigger
- **WHEN** a person lists the inbox from the first checkout
- **THEN** it lists the steward's digest item with that trigger, once

### Requirement: `coding-loop/FR-517` - a paused steward's unit does not start

The `lagrange-steward` service unit SHALL carry an `ExecCondition` that runs
the steward's check command before `ExecStart`. The check SHALL exit 0 when
the steward is not held, 1 when it is held, printing who set the hold and why,
and 255 when it cannot read the holds. The unit SHALL stay inactive, not
failed, while the steward is held.

#### Scenario: the unit names the check {#coding-loop/FR-517/S1}
- **GIVEN** the `loop_host` role rendered for a host with the steward enabled
- **WHEN** the steward's service unit is read
- **THEN** it has one `ExecCondition` line that runs the check command, before its `ExecStart`

#### Scenario: a held steward does not start {#coding-loop/FR-517/S2}
- **GIVEN** `pause --steward` run in another checkout of the repository
- **WHEN** the check command runs from the steward's checkout
- **THEN** it exits 1 and prints who paused it, and after `resume --steward` it exits 0

### Requirement: `coding-loop/FR-312` - the watch backs off an identical refusal

The watch SHALL key each refused start (a loop ended `refused` with a
`refused_start` event) by its change, its kind (`code` or `plan`), the
tree of `openspec/changes/<change>/` at the loop's base commit, and the
shape of its reasons, with ids, commit shas and numbers aside as in
`coding-loop/FR-286`. Refusals in a row with one key are identical. While
the newest loop of a change and kind is refused, the watch SHALL NOT
start that change and kind again before its backoff has passed since that
refusal: 15 minutes after the first identical refusal, doubled after each
further one, at most 4 hours. A base move that leaves the change tree the
same SHALL NOT reset the backoff. A change tree that differs from the
key's, at the commit the watch reads, SHALL let the watch start the change
on that tick, and a refusal with another reason shape SHALL start a new
count. While it holds a change, the watch SHALL list it as waiting with a
reason naming the refused run, the first line of its reason, the count of
identical refusals and the time of the next start. From the second
identical refusal the watch SHALL keep one open inbox item for the
orchestrator per change and kind, naming the reason and the count, and
SHALL close it on the first start of that change and kind that is not
refused. A refused plan run SHALL be held by this requirement and not by
`coding-loop/FR-281`.

#### Scenario: a base move does not repeat a refusal {#coding-loop/FR-312/S1}
- **GIVEN** an approved, planned fixture change whose code loop was refused at base commit A with "fails openspec validate --strict: Unknown item", and a commit B on the base that touches another change only
- **WHEN** the watch ticks at B 5 minutes after the refusal
- **THEN** the `:start` seam is not called, no `Loop` row is created, and the change waits with a reason naming the refused run, "Unknown item", the count 1 and the time 15 minutes after the refusal

#### Scenario: the backoff doubles and is capped {#coding-loop/FR-312/S2}
- **GIVEN** a change refused with one key twice, the second refusal at time T
- **WHEN** the watch ticks at T plus 29 minutes, at T plus 31 minutes, and, after six more identical refusals, 3 hours 59 minutes and 4 hours 1 minute after the last
- **THEN** it starts the change at T plus 31 minutes and at 4 hours 1 minute, and at neither earlier tick

#### Scenario: a changed change or reason starts at once {#coding-loop/FR-312/S3}
- **GIVEN** a change held 1 minute after an identical refusal
- **WHEN** a commit that edits the change's `tasks.md` lands on the base and the watch ticks, and, in a second run, the next refusal of the change gives another reason
- **THEN** the first tick starts the change, and after the other reason the count reads 1 and the backoff 15 minutes

#### Scenario: a refused plan run is retried after its backoff {#coding-loop/FR-312/S4}
- **GIVEN** an approved change without a plan under `plan_approval: :auto` whose plan run was refused, with the change text unchanged since
- **WHEN** the watch ticks 10 minutes and 16 minutes after the refusal
- **THEN** the first tick plans nothing and lists no `coding-loop/FR-281` reason for the change, and the second tick starts a plan run of it

#### Scenario: the orchestrator hears of a repeated refusal once {#coding-loop/FR-312/S5}
- **GIVEN** a change refused with one key once
- **WHEN** it is refused a second and a third time, and then a start of it is not refused
- **THEN** after the second refusal one open inbox item for the orchestrator names the change, the reason and the count 2, after the third the same item reads 3 and no second item exists, and after the start the item is closed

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

### Requirement: `coding-loop/FR-314` - `metrics` counts refused starts and crashed loops

`Status.health_metrics/3` SHALL count, for each UTC day and in the total
row, the `refused_start` events and the `crashed` events of the
repository, by the day each was recorded, as `refused` and `crashed`.
`mix lagrange.loop metrics` SHALL print both on each line and in its
JSON. A day with a refused start or a crashed loop SHALL NOT be
`unattended`.

#### Scenario: a day of refusals and a crash {#coding-loop/FR-314/S1}
- **GIVEN** in the repository on 2026-11-10 two `refused_start` events and one `crashed` event, none of the events `coding-loop/FR-275` reads, and one `refused_start` event of another repository
- **WHEN** `health_metrics(root, 1, ~U[2026-11-10 23:00:00Z])` runs
- **THEN** the day row has `refused` 2, `crashed` 1, `idle_hours` 0.0 and `unattended` false, and the total row has `refused` 2 and `crashed` 1

#### Scenario: the printed line names both {#coding-loop/FR-314/S2}
- **GIVEN** the store of `coding-loop/FR-314/S1` and a second day with neither
- **WHEN** `mix lagrange.loop metrics --days 2` runs, and then with `--json`
- **THEN** the line of 2026-11-10 holds `refused 2  crashed 1` and no `unattended`, the other day's line holds `refused 0  crashed 0` and `unattended`, and the JSON rows carry the same numbers

### Requirement: `coding-loop/FR-315` - the preflight validates the change at the commit the run starts from

The preflight of `coding-loop/FR-021` SHALL validate each change with
`openspec validate CHANGE --strict` over the `openspec/` tree of the
commit the run starts from (the start point of `Runner.run/3`, the base
or `origin/green`), extracted into a temporary directory that is removed
afterwards, and SHALL NOT read the working tree of the loop's checkout
for it. A checkout detached on an older or a newer commit, or with
uncommitted edits under `openspec/`, SHALL neither refuse a change that
validates at the start commit nor admit one that does not. A start
commit that cannot be read SHALL be the one reason "the base ref ... is
missing" that the preflight already gives, not a validation failure.

#### Scenario: a lagging checkout does not refuse a change {#coding-loop/FR-315/S1}
- **GIVEN** a fixture repository whose base holds a valid change C, and the loop's checkout detached on an older commit that has no `openspec/changes/C/`
- **WHEN** the preflight runs for C with the base as its start commit and the real `openspec` validation
- **THEN** it returns no reason, and the checkout's HEAD and working tree are as before

#### Scenario: a checkout does not admit a change the base breaks {#coding-loop/FR-315/S2}
- **GIVEN** a base commit whose change C fails `openspec validate --strict`, and the loop's checkout holding an older, valid copy of C in its working tree
- **WHEN** the preflight runs for C with the base as its start commit
- **THEN** it returns one reason "C fails openspec validate --strict", and no temporary directory of the run is left

### Requirement: `coding-loop/FR-316` - a plan run never lowers a status and never plans work already planned

The watch SHALL NOT start a plan run for a change whose status is past
`approved`, for a change whose `tasks.md` holds a ticked task, or for an
approved change that already holds `tasks.md`, whether or not it has a
`design.md`; `plan: ready` SHALL NOT override a ticked task. Under
`plan_approval: :auto` the plan run of `coding-loop/FR-027` stays for an
approved change with no `tasks.md`. A plan run SHALL NOT write a status
lower than the one the change has at the run's start commit. When the
reviewer of `coding-loop/FR-027` blocks a plan of an approved change, the
run SHALL keep the status, SHALL land nothing on the base, SHALL keep the
plan on its branch `plan/<change>/<run>`, and SHALL open one question for
the person that names the branch and the reviewer's findings; this
replaces `coding-loop/FR-027`'s landing as a draft for a change that was
approved.

#### Scenario: an approved change with tasks and no design is not planned {#coding-loop/FR-316/S1}
- **GIVEN** under `plan_approval: :auto` an approved fixture change holding `proposal.md`, `specs/`, a contract and a `tasks.md` with one ticked and one open task, and no `design.md`
- **WHEN** the watch ticks three times
- **THEN** it starts no plan run of the change and creates no `Loop` row of kind `plan`

#### Scenario: a blocked plan keeps the approval {#coding-loop/FR-316/S2}
- **GIVEN** an approved change with no `tasks.md` under `plan_approval: :auto` and a reviewer that blocks the plan with one finding
- **WHEN** its plan run ends
- **THEN** the base's `.openspec.yaml` of the change still reads `status: approved`, the base head is the commit the run started from, the branch `plan/<change>/<run>` holds the plan, and one open question names that branch and the finding

#### Scenario: no status is lowered {#coding-loop/FR-316/S3}
- **GIVEN** a plan run of a change whose status at the start commit is `approved`, and a planner turn that writes `status: draft` into its `.openspec.yaml`
- **WHEN** the run lands its plan
- **THEN** the landed `.openspec.yaml` reads `status: approved`, and a `status_kept` run event names the status the turn wrote

### Requirement: `coding-loop/FR-317` - plan output reaches the base only through the landing

A plan run SHALL commit only on its own branch, and its commits SHALL
reach the base branch only through the landing of `coding-loop/FR-032`,
as one merge commit whose second parent is the run's branch. No other
code path of the watch or of a plan run SHALL commit, reset or update a
ref on the base branch.

#### Scenario: one merge per landed plan {#coding-loop/FR-317/S1}
- **GIVEN** an approved change with no `tasks.md` whose plan run the reviewer passes
- **WHEN** the run ends
- **THEN** the base moved by exactly one merge commit whose first parent is the start commit and whose second parent is the tip of `plan/<change>/<run>`, and `git log --first-parent` of the base shows no other new commit

#### Scenario: a run that does not land leaves the base alone {#coding-loop/FR-317/S2}
- **GIVEN** a plan run whose landing fails its gate
- **WHEN** the run ends
- **THEN** the base ref is the start commit and the run has a `plan_not_landed` event

### Requirement: `coding-loop/FR-318` - a diverged local base is one inbox item

When the loop's local base branch and its upstream have diverged
(`coding-loop/FR-268`), the watch SHALL keep one open inbox item for the
orchestrator per base branch, keyed `diverged:<branch>`, naming the
branch's and the upstream's commits, the count of commits only on each
side and the subjects of up to five local-only commits, and updated in
place while the divergence lasts. It SHALL close the item on the first
tick that finds the branch equal to, behind or ahead only of its
upstream. `mix lagrange.loop status` SHALL print the same facts on one
line while the item is open. The watch SHALL go on reading the local
branch, as `coding-loop/FR-268` says.

#### Scenario: divergence opens one item {#coding-loop/FR-318/S1}
- **GIVEN** a loop checkout whose `main` holds two commits its upstream lacks and whose upstream gained one commit
- **WHEN** the watch ticks twice
- **THEN** one open item keyed `diverged:main` names both commits, `2` local and `1` upstream and the two local subjects, no second item exists, and `status` prints a line holding `diverged`

#### Scenario: the item closes when the divergence ends {#coding-loop/FR-318/S2}
- **GIVEN** the open item of `coding-loop/FR-318/S1`
- **WHEN** the local commits are reset away by a person so `main` is behind its upstream, and the watch ticks
- **THEN** `main` is fast-forwarded by `coding-loop/FR-268`, the item is closed, and `status` prints no `diverged` line

### Requirement: `coding-loop/FR-319` - the watch reads a product's loop settings only with the code of the same commit

Before the watch moves its checkout onto a new base commit
(`coding-loop/FR-268`) it SHALL compare the Lagrange pin in that
commit's `mix.lock` with the pin of the code its BEAM runs. When they
differ it SHALL NOT move the checkout, SHALL NOT evaluate that commit's
`.gatehouse.exs`, and SHALL start no loop, no plan run and no staging
deploy; it SHALL keep one open inbox item for the orchestrator keyed
`pin:<branch>` naming both pins and the commit; it SHALL then move the
checkout, run `mix deps.get`, and exit with status 75 so its service
starts it on the new pin, the restart path of `coding-loop/FR-310`
(change `restart-the-watch-on-new-code`). A `deps.get` that fails SHALL
leave the checkout on the old commit, keep the item with the command's
last lines, and retry on the next tick, with no exit. Settings that the
running code cannot read SHALL be one reason in the tick and the same
inbox item, not a raise that ends the BEAM. The started watch SHALL
close the item on its first tick at the new pin.

#### Scenario: a new pin stops the watch before it reads the settings {#coding-loop/FR-319/S1}
- **GIVEN** a fixture product checkout whose BEAM runs Lagrange pin A, and a base commit that pins B and adds a `staging: [deploy: ...]` key pin A does not know
- **WHEN** the watch ticks with a `deps.get` seam that succeeds
- **THEN** no `ArgumentError` is raised, the `:start` seam is never called, one open item keyed `pin:main` names A, B and the commit, the checkout is at the new commit after the `deps.get` seam ran, and the watch exits with `{:shutdown, 75}`

#### Scenario: a failed fetch keeps the old code running {#coding-loop/FR-319/S2}
- **GIVEN** the repository of `coding-loop/FR-319/S1` and a `deps.get` seam that fails with "could not fetch"
- **WHEN** the watch ticks twice
- **THEN** the checkout stays on the old commit, the watch does not exit, the same single item holds "could not fetch", and the seam ran once per tick

#### Scenario: unreadable settings are a reason, not a crash {#coding-loop/FR-319/S3}
- **GIVEN** a checkout at the running pin whose `.gatehouse.exs` holds a `loop:` key the code rejects
- **WHEN** the watch ticks
- **THEN** the tick returns with the rejection as its one waiting reason, starts nothing, the item names the key, and the watch keeps ticking
