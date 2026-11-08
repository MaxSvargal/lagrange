# coding-loop Specification

## Purpose

The coding loop runs a change through an agent from a person's chat, within limits the person sets: the orchestrator skill, the lane protocol and the loop's MCP server. This spec holds the loop's requirements that have landed so far, starting with installing the shipped skills and the loop's MCP entry for Claude Code and Cursor.

## Requirements

### Requirement: `coding-loop/FR-128` - one command installs the shipped skills for Claude Code and Cursor

`mix gatehouse.openspec.skills --agents AGENTS` SHALL copy every skill
folder under the gatehouse-openspec package's `priv/claude_plugin/skills/`
into each named agent's skill folder under the scope's root: the project
directory for `--scope project` (the default), the home directory for
`--scope user`. `claude` SHALL be served from `.claude/skills/<name>/` and
`cursor` from `.cursor/skills/<name>/`, except that `cursor` SHALL get no
copy of its own when `claude` is installed in the same scope, because
Cursor reads `.claude/skills/`. The command SHALL record each file it
writes, by path relative to the root and SHA-256 of what it wrote, in
`.gatehouse/skills.json` under the root, and a second run with an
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
the command SHALL set the `lagrange-loop` entry of `mcpServers` to
`{"command": "mix", "args": ["lagrange.loop", "mcp"]}` in `.mcp.json`
for `claude` and in `.cursor/mcp.json` for `cursor`, creating the file
when it is missing and keeping every other key, and SHALL record the
entry's SHA-256 under the same rules as a file: an entry it did not
write or that changed since is reported and left. When the module does
not load it SHALL write no MCP entry and SHALL say the loop is not
installed. At user scope it SHALL write no MCP entry and SHALL print the
`claude mcp add` command for the person to run in a project.
`--uninstall` SHALL remove an entry that matches its record.

#### Scenario: both agents get the entry {#coding-loop/FR-131/S1}
- **GIVEN** a project whose `.mcp.json` holds another server, and a loadable loop module
- **WHEN** the command runs with `--agents claude,cursor`
- **THEN** `.mcp.json` holds the other server unchanged and the `lagrange-loop` entry, and `.cursor/mcp.json` holds the `lagrange-loop` entry

#### Scenario: no loop, no entry {#coding-loop/FR-131/S2}
- **GIVEN** a project where the loop module does not load
- **WHEN** the command runs
- **THEN** no `.mcp.json` or `.cursor/mcp.json` exists and the output says the loop is not installed

#### Scenario: a person's own entry {#coding-loop/FR-131/S3}
- **GIVEN** a `.cursor/mcp.json` whose `lagrange-loop` entry a person wrote over SSH, with no record
- **WHEN** the command runs with `--agents cursor`
- **THEN** the entry is unchanged and reported as foreign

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
`Gatehouse.OpenSpec.TaskCommit.message/3`, SHALL be `CHANGE TASK: TEXT`,
TEXT being the first sentence of the task's first line, cut at a word
boundary to at most 50 characters; the trailers `Change:` and `Task:` SHALL
follow as before.

#### Scenario: the sentence is cut at a word {#coding-loop/FR-237/S1}
- **GIVEN** a task "Prove the test kit under rootless, after 3.5. As each account starts it runs more"
- **WHEN** its commit message is built
- **THEN** the subject is `c 3.6: Prove the test kit under rootless, after 3.5`, and a longer sentence ends at the last whole word within 50 characters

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
