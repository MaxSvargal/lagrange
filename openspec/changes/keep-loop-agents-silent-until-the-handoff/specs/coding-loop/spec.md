## ADDED Requirements

### Requirement: `coding-loop/FR-221` - a loop agent writes no text between tool calls, and the platform counts the text it does write

Every loop role's system prompt (`Lagrange.Loop.Prompt`), the plugin's
`lane-worker` agent definition and the lane protocol skill SHALL each
hold one quiet rule, byte for byte the same text: write no text between
tool calls; put prose only in files, commit messages, spec and SCR text,
log rows and the handoff record of `coding-loop/FR-222`; do not repeat a
tool result or restate the task. The loop SHALL pass the agent CLI no
cap on thinking, and a session's effort SHALL stay the class entry's
(`coding-loop/FR-165`). The session ingest SHALL count, per agent
session, `narration_bytes` and `narration_blocks`: the bytes and the
number of assistant text blocks that are not part of the final answer
of `coding-loop/FR-222`, thinking blocks excluded, and SHALL store those
two counts and no text (`verification/FR-1128`). The practice ingest of
`coding-loop/FR-204` SHALL raise a seventh signal, `narration`, for a
session whose `narration_bytes` exceed `.gatehouse.exs`
`waste: [narration_bytes:]`, and `priv/claude_plugin/practices.tsv` SHALL
hold one row that names it. No hook SHALL deny or rewrite an agent's
text.

#### Scenario: every role carries the rule {#coding-loop/FR-221/S1}
- **GIVEN** the loop's roles (`planner`, `coder`, `reviewer` and the lane worker)
- **WHEN** each role's system prompt is built
- **THEN** each holds the quiet rule exactly once, with the same bytes

#### Scenario: the three homes agree {#coding-loop/FR-221/S2}
- **GIVEN** the quiet rule in `Lagrange.Loop.Prompt`, in the `lane-worker` definition and in the lane protocol skill
- **WHEN** the name-and-text check runs
- **THEN** it passes, and with one word changed in one home it fails naming that home

#### Scenario: thinking and effort are left alone {#coding-loop/FR-221/S3}
- **GIVEN** a class entry with effort `high`
- **WHEN** the runner builds the agent CLI arguments and environment for that class
- **THEN** the effort argument is `high`, and no argument or variable caps thinking tokens

#### Scenario: narration is counted, thinking and the answer are not {#coding-loop/FR-221/S4}
- **GIVEN** a recorded transcript of one session with three text blocks of 120, 80 and 40 bytes between tool calls, a thinking block of 5000 bytes and a final answer
- **WHEN** the session ingest reads it
- **THEN** it stores `narration_bytes: 240` and `narration_blocks: 3`, and the stored row holds no text

#### Scenario: the signal fires over the floor {#coding-loop/FR-221/S5}
- **GIVEN** `waste: [narration_bytes: 2000]` and two sessions with `narration_bytes` of 2000 and 2001
- **WHEN** the practice ingest runs
- **THEN** it raises `narration` for the second session only, and `practices.tsv` holds the row that names `narration`

### Requirement: `coding-loop/FR-222` - a task or lane ends in one handoff record that the platform fills and the next reader parses

At the end of a task or lane the platform SHALL write one record against
the schema `lagrange.handoff/1`, stored as a run event, with: `status`
(`done`, `partial`, `parked`, `over_budget`, `context_stop`,
`environment` or `failed`), `head` and `base` shas, `shas` (the commits
of the run), `tasks` (the ids ticked and the ids left open), `gates` (a
name, a verdict and a log path for each gate run since the base),
`failures` (a test or step key, its file and its class, from the failure
report), `open` and `decisions`. The tooling SHALL compute every field
except `open` and `decisions` from git, the verdict record, the failure
report and the run's events; the agent's final answer, validated against
the loop's schema, SHALL hold only `open` and `decisions` (each at most
10 strings of at most 200 characters) and, for a `partial` end, the
`stable_files` and `rest_tokens` of `coding-loop/FR-053`. A longer string
SHALL be cut to 200 characters and counted in `truncated`, with no
repair turn. A task whose final answer is missing or invalid SHALL still
get a record, built from state with empty `open` and `decisions`, and
SHALL NOT be sent a repair turn for it. The next session's handoff
(`coding-loop/FR-033`) and the orchestrator's lane report
(`coding-loop/FR-154`) SHALL be built from the latest record, and no
other prose SHALL cross a session boundary. `Lagrange.Loop.Handoff.Render`
SHALL be the only code that renders a record as text, and SHALL be called
only where a person reads: the person queue, the landing summary, and a
report asked for with `mix lagrange.loop handoff-record ID --render`.

#### Scenario: the tooling fills the computed fields {#coding-loop/FR-222/S1}
- **GIVEN** a task that made two commits, ticked task 1.1, left 1.2 open, ran `precommit` with one failing test, and ended with the answer `open: ["1.2 needs the fixture"]`
- **WHEN** the run ends
- **THEN** the record holds the two shas, `tasks` with 1.1 ticked and 1.2 open, the `precommit` verdict and log path, the failing test's key, file and class, and `open` of one string

#### Scenario: an agent cannot set a computed field {#coding-loop/FR-222/S2}
- **GIVEN** a final answer that also names `status: done` and a `head` that is not the branch tip
- **WHEN** the run ends with the check failing
- **THEN** the record's `status` is `failed`, its `head` is the branch tip, and the answer's extra fields are dropped

#### Scenario: a long string is cut, not repaired {#coding-loop/FR-222/S3}
- **GIVEN** a final answer whose `decisions` holds a string of 900 characters
- **WHEN** the run ends
- **THEN** the record holds that string cut to 200 characters, `truncated` is 1, and no further model turn ran

#### Scenario: a missing answer still yields a record {#coding-loop/FR-222/S4}
- **GIVEN** a session that was stopped before it wrote a final answer
- **WHEN** the run ends
- **THEN** a record exists with `open: []`, `decisions: []`, the computed fields from state, and no repair turn ran

#### Scenario: the next session starts from the record {#coding-loop/FR-222/S5}
- **GIVEN** a record for task 1.1 and a new session for task 1.2
- **WHEN** the runner builds the new session's handoff
- **THEN** the handoff holds the record's `shas`, `tasks`, `failures`, `open` and `decisions`, and no text taken from the earlier session's transcript

#### Scenario: prose is rendered only for a person {#coding-loop/FR-222/S6}
- **GIVEN** a record and a waiting question in the person queue
- **WHEN** the queue entry and the landing summary are built
- **THEN** both text bodies come from `Lagrange.Loop.Handoff.Render`, and a source search finds no other caller of it than the queue, the landing summary and `handoff-record --render`

### Requirement: `coding-loop/FR-223` - every prompt puts its stable part first, the stable part is frozen for the run, and each session records how much of its first call the cache served

Every prompt and brief the loop sends SHALL be the concatenation of a
stable part and a variable part, in that order. The stable part SHALL
hold the rules, the practice file, the usage rules and the task table,
and no value that changes during a run (no time, no budget left, no
peak, no task id). The variable part SHALL hold the task, the handoff
and the budget left. The runner SHALL render the stable part once at the
start of a run to a file, keyed by its sha-256, and every session of the
run SHALL read that file, so a change to a rules file during the run
reaches the next run only. Each session's start event SHALL record the
prefix hash, and the session's first call SHALL record its
`cache_read_share`: cache-read tokens over input, cache-creation and
cache-read tokens, from the agent CLI's stream. A session of a run whose
prefix hash differs from the run's SHALL be recorded as `prefix_drift`.

#### Scenario: the order of a prompt {#coding-loop/FR-223/S1}
- **GIVEN** a task and its handoff
- **WHEN** a coder prompt is built
- **THEN** the task, the handoff and the budget left come after the last byte of the stable part, and the stable part holds none of them

#### Scenario: a mid-run edit does not reach the run {#coding-loop/FR-223/S2}
- **GIVEN** a run whose stable part was rendered, then an edit to one rules file, then a second session of the same run
- **WHEN** the second session's prompt is built
- **THEN** its stable part is byte for byte the first session's, and a run started after the edit has the new bytes and a new hash

#### Scenario: the hash is recorded and compared {#coding-loop/FR-223/S3}
- **GIVEN** two sessions of one run, the second built with a stable part that differs by one byte
- **WHEN** both start
- **THEN** each start event holds its prefix hash, and the second is recorded as `prefix_drift`

#### Scenario: the first call's cache share is read from the stream {#coding-loop/FR-223/S4}
- **GIVEN** a recorded stream whose first call reports 100 input, 200 cache-creation and 700 cache-read tokens
- **WHEN** the runner reads it
- **THEN** the session records `cache_read_share` 0.7

### Requirement: `coding-loop/FR-224` - a missing tool or service stops a task at once, goes to the host with its fix, and costs no coder turn

A gate step MAY declare `services:` beside `tools:`
(`converge-a-loop-host-in-one-command`), each a name with a probe
command. When a declared tool or service is missing, the step SHALL end
`environment` with its kind (`tool` or `service`) and a one-line install
hint, under the outcome and the exit code 75 of `testing/FR-1059`. A
`PostToolUse` hook, `environment-hint.sh`, SHALL read an agent's own
Bash command result under `GATEHOUSE_LOOP=1`, and when the command was
not found or a declared service refused the connection SHALL add one
line, `environment: NAME missing - host fix: HINT - stop and end with
status environment`, and add nothing for any other failure. The
runner SHALL end a task whose record has status `environment`, or whose
gate returned 75, `waiting` with an event naming the kind, the name and
the hint, SHALL send that event to the orchestrator and not to the
coder, SHALL spend no coder turn and count no repair or restart while it
waits, and SHALL re-run the probe on its next tick and resume the task
from its record when the probe passes.

#### Scenario: a gate step with a missing tool {#coding-loop/FR-224/S1}
- **GIVEN** a gate step that declares `tools: [jq]` on a host without `jq`
- **WHEN** the gate runs
- **THEN** the step ends `environment` with kind `tool` and the install hint, and the run exits 75

#### Scenario: a service that is down {#coding-loop/FR-224/S2}
- **GIVEN** a step that declares `services: [postgres]` and a probe that fails
- **WHEN** the gate runs
- **THEN** the step ends `environment` with kind `service` and the hint, and its test commands did not run

#### Scenario: the hook adds one line for an environment failure only {#coding-loop/FR-224/S3}
- **GIVEN** the hook with `GATEHOUSE_LOOP=1`, one Bash result that is `jq: command not found` and one that is an ordinary test failure
- **WHEN** the hook reads each
- **THEN** it adds the one-line hint for the first and nothing for the second

#### Scenario: the wait costs no coder turn {#coding-loop/FR-224/S4}
- **GIVEN** a task that ended with status `environment`
- **WHEN** the runner handles it
- **THEN** the run is `waiting` with an event naming the kind, name and hint, the orchestrator's feed holds it, and no coder turn, repair or restart was counted

#### Scenario: the task resumes when the host is fixed {#coding-loop/FR-224/S5}
- **GIVEN** the waiting task of S4 and a probe that now passes
- **WHEN** the runner ticks
- **THEN** the task resumes from its record in a new session

### Requirement: `coding-loop/FR-225` - a task has a spend budget, and tokens per task are a metric compared before and after

`loop: [task_budget: [CLASS: N]]` SHALL set the most weighted tokens
(the weights of `coding-loop/FR-060`) a task of that class may spend. A
class with no entry SHALL have no budget until `route: [min_sample:]`
finished tasks of the class exist, and then SHALL have
`loop: [task_budget_factor:]` (default 3.0) times their median. The
runner SHALL add each model call's weighted tokens to its task's spend
as the stream reports it, a subagent's calls (`coding-loop/FR-227`)
included. When the spend passes the budget the runner
SHALL stop the session at that call and count the task as overflowed
with kind `spend` (`coding-loop/FR-053`), keep the diff under its ref,
write the handoff record with status `over_budget`, and park the task
with the reason `budget`. `mix lagrange.loop continue TASK --budget N`
SHALL start a new session from the record with a raised budget. `status`
and `metrics` SHALL show, per class, weighted tokens per closed task,
the output share, `narration_bytes` and the first-call `cache_read_share`,
and `metrics --compare DATE` SHALL compare the 14 days before DATE with
the 14 days after, for the classes that have a finished task in both.

#### Scenario: passing the budget stops the task {#coding-loop/FR-225/S1}
- **GIVEN** `task_budget: [coder: 100000]` and a stream whose calls bring a task's spend to 100001
- **WHEN** the runner reads that call
- **THEN** the session stops there, the diff is kept under a ref, the record has status `over_budget`, and the task is parked with the reason `budget`

#### Scenario: no budget until a sample exists {#coding-loop/FR-225/S2}
- **GIVEN** no `task_budget:` for a class, `min_sample: 8`, and 7 finished tasks of the class
- **WHEN** the runner starts the next task, then one more finishes and another starts
- **THEN** the first has no budget and the second has `task_budget_factor` times the median of 8

#### Scenario: a person raises the budget {#coding-loop/FR-225/S3}
- **GIVEN** the parked task of S1
- **WHEN** `mix lagrange.loop continue TASK --budget 150000` runs
- **THEN** a new session starts from the record with a budget of 150000

#### Scenario: the per-class figures {#coding-loop/FR-225/S4}
- **GIVEN** finished tasks of two classes with known tokens, output tokens, narration and first-call cache shares
- **WHEN** `status` and `metrics --json` run
- **THEN** both show for each class the same tokens per closed task, output share, `narration_bytes` and `cache_read_share`

#### Scenario: before and after, on the same classes {#coding-loop/FR-225/S5}
- **GIVEN** events for 14 days before and 14 days after a date, a class present in both and a class present only after
- **WHEN** `metrics --compare DATE` runs
- **THEN** it prints the two figures and the change for the first class and omits the second

### Requirement: `coding-loop/FR-226` - a loop session hands off early at a stable point on cost and quality, compaction stays a counted safety valve, and a repair restarts fresh when the context is large

`loop: [stop_share:]` (default 0.6) SHALL be a share of the session's
model window, chosen for cost and quality and not for where the client
compacts. When a session's peak context (`coding-loop/FR-052`) reaches
`stop_share` times the window, or the soft limit of `coding-loop/FR-053`,
whichever is lower, the runner SHALL tell the coder to reach a stable
point and SHALL end the session with a handoff record of status
`context_stop`; the next session SHALL start from that record, the
branch's `git log` and the task ledger. The agent CLI's automatic
compaction SHALL stay on as a safety valve and SHALL NOT be sent as a
command. Where the installed CLI version offers a setting or variable
that moves the point at which it compacts, the runner SHALL set it so the
valve fires no lower than `stop_share` plus `loop: [compact_margin:]`
(default 0.25) of the window; the name of that setting SHALL be the one
recorded by a run of the installed version, not a guessed one. A
compaction in a loop session SHALL be an incident: the runner SHALL append
a `compaction` incident event with the task, the session's peak and the
window, SHALL record kind `compacted` (`coding-loop/FR-053`), and SHALL
count it in `compactions` of the handoff record and of `metrics`. A repair
(`coding-loop/FR-004`) SHALL resume the task's session only while the
task has had fewer than `loop: [repair_resume_rounds:]` (default 1)
repair rounds in it and the session's peak is below `stop_share` times the
window; otherwise it SHALL start a fresh session on the same model whose
prompt holds the handoff record, the open findings and the coder's last
`open` and `decisions`, and that session SHALL count as a repair round,
not as the restart of `coding-loop/FR-004`. `status` and `metrics` SHALL
show, per band of a closed task's session peak (below 0.4, 0.4 to
`stop_share`, and above `stop_share` of the window), tokens per closed
task and reviewer rejections, so the threshold is moved on those figures.
`mix lagrange.loop handoff --check` (`coding-loop/FR-198`) SHALL answer
`due: context` at a size lower than the one at which the client compacts,
and the orchestrator skill SHALL say to hand off at the next batch
boundary from its handoff file, never to compact and then reset, to send
a bulky read to a subagent, and to clear a stale tool result in place of
summarising it.

#### Scenario: the early stop writes a record {#coding-loop/FR-226/S1}
- **GIVEN** `stop_share: 0.6`, a model window of 200000 and a stream whose peak context reaches 120000 during task 1.1
- **WHEN** the runner reads that call
- **THEN** the coder is told to reach a stable point, the session ends with a record of status `context_stop`, and the next session starts from that record, the branch log and the ledger

#### Scenario: the lower limit wins {#coding-loop/FR-226/S2}
- **GIVEN** `stop_share: 0.6`, a window of 200000, `session_tokens: 220000` and `soft_share: 0.8` (176000), and then `soft_share: 0.5` (110000)
- **WHEN** a session's peak reaches 110000 in the second case
- **THEN** the second case stops at 110000 and the first at 120000

#### Scenario: compaction stays on, far above the stop {#coding-loop/FR-226/S3}
- **GIVEN** `stop_share: 0.6`, `compact_margin: 0.25` and a recorded installed CLI version that offers a setting for its compaction point
- **WHEN** the runner builds the agent CLI arguments and environment
- **THEN** that recorded setting is set to at least 0.85 of the window, automatic compaction is not switched off, and no compaction command is sent

#### Scenario: a compaction is an incident {#coding-loop/FR-226/S4}
- **GIVEN** a recorded stream with one compaction event
- **WHEN** the runner reads it
- **THEN** a `compaction` incident event is appended with the task, the peak and the window, the task is overflowed with kind `compacted`, the record's `compactions` is 1, and `metrics` shows the count

#### Scenario: a repair resumes only while the session is small {#coding-loop/FR-226/S5}
- **GIVEN** `repair_resume_rounds: 1`, a task whose session peak is 50000 of a 200000 window and whose check fails
- **WHEN** the first repair runs, the check fails again, and the second repair runs
- **THEN** the first resumes the session, the second starts a fresh session on the same model from the record, the findings and the last `open`, the restart of `coding-loop/FR-004` is not used, and both count as repair rounds

#### Scenario: a repair at the threshold starts fresh at once {#coding-loop/FR-226/S6}
- **GIVEN** a task whose session peak is 125000 of a 200000 window with `stop_share: 0.6` and no repair yet
- **WHEN** its check fails and the repair runs
- **THEN** the repair starts a fresh session from the record, and does not resume

#### Scenario: the bands are shown {#coding-loop/FR-226/S7}
- **GIVEN** closed tasks whose session peaks are 60000, 100000 and 140000 of a 200000 window, with different tokens and rejections
- **WHEN** `metrics --json` runs
- **THEN** it shows tokens per closed task and reviewer rejections for the three bands

#### Scenario: the orchestrator is told before it compacts {#coding-loop/FR-226/S8}
- **GIVEN** `handoff: [context_tokens: 120000]` for a client that compacts at 160000
- **WHEN** `handoff --check` runs with a reported size of 120000
- **THEN** it answers `due: context`, and the orchestrator skill's text says to hand off at a batch boundary, to send bulky reads to a subagent and to clear stale tool results

### Requirement: `coding-loop/FR-227` - each role declares whether it may spawn subagents, on which model and how many, and their tokens count against the task

`loop: [roles: [ROLE: [subagents: [allow:, model:, max:]]]]` SHALL
declare, for each loop role, whether its agent may spawn subagents
(`allow:`, default false), the model they run on (`model:`, required
when `allow:` is true, and a model of the lowest tier in the class table
for read-only exploration), and the most spawns per task (`max:`,
default 3). The runner SHALL build the agent CLI's tool list
(`--tools`) without the subagent-spawning tool for a role with `allow:`
false and with it for a role with `allow:` true, and SHALL load a
`PreToolUse` hook that denies a spawn beyond `max:`, a spawn while another
subagent of the task is running, a spawn made from inside a subagent, and
a spawn that names another model; the denial SHALL name the rule. Parallel
work SHALL be the loop's (lanes), not an agent's. The weighted tokens of
every subagent (`coding-loop/FR-060`) SHALL count in the task's spend
(`coding-loop/FR-225`). `metrics` SHALL show, per class, subagent spawns
per task and subagent tokens per task, and each spawn SHALL be recorded
with its model and tokens by the agent-usage events of
`coding-loop/FR-168`. The name of the spawning tool and the way a
subagent's model is set SHALL be those recorded from a run of the
installed CLI version. This builds on `--json-schema`, `--max-turns` and
`--max-budget-usd`, which the runner already passes, and changes none of
them.

#### Scenario: a role that may not spawn has no spawn tool {#coding-loop/FR-227/S1}
- **GIVEN** the coder role with `allow: false`
- **WHEN** the runner builds the agent CLI arguments
- **THEN** the tool list holds no subagent-spawning tool

#### Scenario: a role that may spawn gets it, and a model is required {#coding-loop/FR-227/S2}
- **GIVEN** the reviewer role with `allow: true` and no `model:`, then with `model: M-cheap`
- **WHEN** the loop loads its settings
- **THEN** the first is refused naming the role and `model:`, and the second loads with the tool in the reviewer's tool list

#### Scenario: the hook denies a spawn beyond the count {#coding-loop/FR-227/S3}
- **GIVEN** `max: 2` and a task whose agent has spawned two subagents that finished
- **WHEN** it asks for a third
- **THEN** the hook denies it naming `max`, and the spawn count stays 2

#### Scenario: no fan-out and no nesting {#coding-loop/FR-227/S4}
- **GIVEN** `allow: true`, one subagent still running and a spawn request from the parent, then a spawn request from inside the subagent
- **WHEN** the hook reads each
- **THEN** both are denied, the first naming the running subagent and the second naming nesting

#### Scenario: another model is denied {#coding-loop/FR-227/S5}
- **GIVEN** `model: M-cheap` and a spawn request that names `M-dear`
- **WHEN** the hook reads it
- **THEN** it is denied naming the declared model

#### Scenario: subagent tokens count against the task {#coding-loop/FR-227/S6}
- **GIVEN** a task budget of 100000, the parent at 70000 weighted tokens and a subagent that brings 40000 more
- **WHEN** the runner reads the subagent's usage
- **THEN** the task's spend is 110000 and the task is stopped with kind `spend`

#### Scenario: the metric records spawns and tokens {#coding-loop/FR-227/S7}
- **GIVEN** two tasks of one class with 2 and 0 spawns and 30000 and 0 subagent tokens
- **WHEN** `metrics --json` runs
- **THEN** it shows 1 spawn and 15000 subagent tokens per task for the class
