## ADDED Requirements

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
