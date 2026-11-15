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
heavy-run queue. A command word SHALL be one at the start of the command or
after `;`, `&&`, `||`, `|`, `(`, `do`, `then` or `else`; the same words inside
an argument or a quoted string SHALL pass, and so SHALL a `while read` loop.
The coder's tools SHALL NOT include Monitor and SHALL include TaskStop. Under
`turn_waits: :allow` the settings layer SHALL hold neither this rule nor the
refusal of `coding-loop/FR-480`, and the coder's tools SHALL include Monitor.

#### Scenario: a poll on a file is refused {#coding-loop/FR-481/S1}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `until [ -s /tmp/out.exit ]; do sleep 5; done`
- **THEN** the call is refused, and the reason says to run the command in the foreground with an explicit `timeout` and names `mix gatehouse.heavy wait ID`

#### Scenario: a counted poll is refused {#coding-loop/FR-481/S2}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `for i in $(seq 1 30); do grep -q "^exit " log && break; sleep 10; done`
- **THEN** the call is refused

#### Scenario: a background job is refused {#coding-loop/FR-481/S3}
- **GIVEN** the loop's settings layer under the default `turn_waits`
- **WHEN** the coder's Bash call runs `mix test` with `run_in_background` set
- **THEN** the call is refused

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
