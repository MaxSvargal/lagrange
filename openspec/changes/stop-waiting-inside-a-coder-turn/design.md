## Context

A coder turn is one `claude -p --output-format stream-json` process per prompt
(`packages/lagrange_loop/lib/lagrange/loop/agent/cli.ex:159`), resumed with
`--resume` for the next prompt of the session. The process ends when the model
ends its turn. The loop adds a settings layer with `--settings`
(`Lagrange.Loop.Prompt.settings/0`, `loop/prompt.ex:69`) that today holds the Bash
timeouts (600 s default, 3600 s ceiling) and one `PostToolUse` hook, the soft
limit message of `coding-loop/FR-053`.

After each turn the runner grades the worktree with `Gate.check/4` on
`loop: [gate:]` (`loop/runner.ex:1548`) and sends the blocking findings back as a
repair prompt (`Prompt.repair/3`, `coding-loop/FR-003`, `coding-loop/FR-004`).
The coder runs the same gate first because `lagrange-lane-protocol` gives every
role "After each task: the product's commit gate"
(`lagrange-lane-protocol/SKILL.md:60`) and "End the lane with one `mix precommit`" (`lagrange-lane-protocol/SKILL.md:72`).

How a headless turn sees a background job, MEASURED 2026-11-16 on dev1 over
the 40 newest coder transcripts: a finished job's `<task-notification>` is
queued (`queue-operation` `enqueue`) and attached to the model's next request
as a `queued_command` attachment. 122 notices were queued, 91 attached in the
same turn, 31 never attached. 7 foreground calls carry `timedOutAfterMs`: the
CLI moved them to the background at their timeout instead of killing them. The
CLI (2.1.x) gives the coder no tool that blocks on a job id; Monitor is the
only waiting tool the coder holds, and it waits by running a shell loop.

Text alone did not change the habit: lane `fewer-tool-calls` (landed
2026-11-15) rewrote the skill's wait rules (`lagrange-lane-protocol/SKILL.md:102`, `:100`, `:107`), and
the 2026-11-16 sample, taken after it, still shows the polls. This change
therefore enforces the rule in the settings layer as well.

The `result` event of every turn holds `duration_ms` and `duration_api_ms`
(`packages/lagrange_loop/test/fixtures/loop/streams/usage_peak.jsonl`).
`Lagrange.Loop.Agent.Stream.figures/2` counts `tool_calls` (`agent/stream.ex:115`) but
not the calls that hold them, and keeps neither duration.

## Decisions

### D1. The coder proves its diff with the affected tests, the runner proves the task

In a coder turn (the fixed text says the runner commits each task) the coder:

1. runs `mix format` (and `mix gatehouse.fix` where the product has fixes);
2. runs `mix gatehouse.affected --since HEAD` in the foreground: every test
   file whose source closure holds a file the turn changed or added, untracked
   files included (`Gatehouse.Tests.Affected.since/2`). `HEAD` is the runner's
   last task commit, so the selection is this turn's diff;
3. fixes what fails and ends the turn with its closing note.

It runs no `mix precommit`, `mix prepush` or `mix gatehouse.run`. The runner's
check stays the one proof; its findings arrive as the next prompt, as now.
`mix gatehouse.step NAME` stays allowed for one step the coder wants to see,
since a step is short and targeted.

The rule lives in three places, so no one source can drift alone: the coder's
fixed text (`RolePrompt` `@stop`, `role_prompt.ex:13`), the system prompt
(`loop/prompt.ex:14`), and a "Runner commits" branch of `lagrange-lane-protocol`'s
Gates section. The skill keeps `mix precommit` for lanes.

Rejected: keep the in-turn gate and skip the runner's when a green in-turn run
exists on the same tree. The runner would then trust the coder's report of a
gate, and the turn would still hold its seat through the gate.

### D2. A PreToolUse rule refuses waiting shells and in-turn gates

The settings layer gains one `PreToolUse` entry on `Bash` that runs
`packages/lagrange_loop/priv/hooks/turn-waits.sh`. The path reaches the hook as
`$LAGRANGE_LOOP_TURN_HOOK`, set by `Agent.Cli` beside `LAGRANGE_LOOP_SOFT`, so
the settings JSON stays a constant (`coding-loop/FR-033`). The script reads
`tool_input.command` and `tool_input.run_in_background` with `jq` and refuses
(exit 2, the reason on stderr) when a rule of
`packages/lagrange_loop/priv/hooks/turn-waits.rules` matches. The rules file
holds one rule per line, its name, its extended regex and its reason, and is
the one source the script and `Lagrange.Loop.TurnWaits` (D7) both read, so the
refusal and the count of polls that got through cannot drift apart.

Each reason is one line, `turn-waits: RULE refused. Instead: ALTERNATIVE`,
because the coder reads it inside the same turn and acts on it at once:

| Rule | Matches | Instead |
| --- | --- | --- |
| `gate` | a `mix precommit`, `mix prepush` or `mix gatehouse.run` command word | run `mix gatehouse.affected --since HEAD` and end the turn; the runner's gate runs after it |
| `sleep` | `sleep` as a command word | run the command you are waiting on in the foreground with `timeout` up to 3600000; for a heavy-run queue run, `mix gatehouse.heavy wait ID` |
| `until` | an `until ...; do` loop | the same as `sleep` |
| `while-true` | `while true`, `while :` | the same as `sleep` |
| `follow` | `tail -f`, `tail -F`, `--follow` | run the command in the foreground and read its output, or `tail -n 40` a finished log |
| `background` | `run_in_background: true` | run it in the foreground with `timeout` up to 3600000, or leave the full proof to the runner's gate after the turn |

A command word is matched at the start of the command or after `;`, `&&`,
`||`, `|`, `(`, `do`, `then` or `else`, so `grep sleep file` and
`echo "until done"` pass. `while read` loops pass.

Monitor leaves `RolePrompt.tools(:coder)`; TaskStop stays, for a call the CLI
backgrounded at its timeout: the coder stops it and names it in the closing
note's `fragile` field rather than waiting on it.

`loop: [turn_waits: :allow]` (default `:deny`) leaves the hook out of the
settings layer and gives Monitor back, for a product whose tasks need a
long-running helper in the turn.

Rejected: keep the notice wait and add a wait-by-id command. A headless turn
gets a notice only on its next tool round, and a quarter of notices never
arrived; any wait command would itself be a long tool call that holds the
seat. With no background job the turn has nothing to wait for.

### D3. The one wait-by-id command is the heavy-run queue's

`mix gatehouse.heavy wait ID [--deadline MIN]` (`testing/FR-1240`) blocks in
one foreground call until a queued heavy run ends and exits with its status.
It is the platform's wait-by-id command, and every refusal of D2 names it for
a run of that queue. It does not cover a CLI background job, and no new
command is added for one: D2 removes those from the coder's turn. Lanes and
the orchestrator keep their notices, which an interactive session delivers.

### D4. Turn figures: tool wait and tool messages

`Stream.figures/2` gains:

- `tool_wait_ms`: the `result` event's `duration_ms` less `duration_api_ms`,
  floored at 0; `nil` when either is missing;
- `tool_messages`: the model calls whose content holds at least one
  `tool_use`.

`Runner.record_turn/6` (`loop/runner.ex:2131`) records both in the `turn` event, and
the `loop_turn` envelope figures (`loop/runner.ex:2910`) carry them. The keys are
additive; older events read as missing, never as zero.

### D5. `metrics` prints the three figures against fixed targets

`mix lagrange.loop metrics` (`coding-loop/FR-275`) adds three columns per UTC
day and to the total row:

- `wait`: the sum of `tool_wait_ms` over the sum of `wall_ms` of the day's
  `turn` events that hold both, as a percent; target under 40;
- `tools/msg`: the sum of `tool_calls` over the sum of `tool_messages`; target
  at least 1.4;
- `cache/task`: the sum of `cache_read` of the day's `closed` events over their
  count; no target.

A figure over its target is marked `!`. `--json` gives each as a number, or
`null` when the day holds no event with it. The targets are module attributes:
a ratchet over them is the weekly report's business, not this change's.

### D6. The tool-use part of the prompt says what to do, why, and shows it

The last sentence of `@system` (`loop/prompt.ex:20`, "Batch independent tool calls
in one message, and wait for a backgrounded job's completion notice rather
than polling") gives way to three tagged blocks, in the style of Anthropic's
prompting guidance: positive instructions, one reason clause each, and one
short good and bad example. The reasons are the two costs the measurement
shows: every model call re-reads the session's cached prefix (82k tokens per
message), and a waiting turn holds one of the host's turn slots.

```text
<use_parallel_tool_calls>
When calls do not depend on each other, make them all in one message: each message re-reads the cached prefix, so one message with three calls costs one round trip and three messages cost three.
Good: one message holding Read lib/a.ex, Read lib/b.ex and Grep "def run" lib/
Bad: a message with Read lib/a.ex, then a message with Read lib/b.ex, then a message with the Grep
</use_parallel_tool_calls>
<finish_the_turn>
After your edits run `mix format` and `mix gatehouse.affected --since HEAD` in the foreground, fix what fails, and end the turn with the closing note: the runner runs the full gate after the turn and sends its findings as your next prompt.
Good: mix gatehouse.affected --since HEAD; 2 failures; fix; rerun; closing note
Bad: mix precommit; sleep 60; read its log; closing note
</finish_the_turn>
<long_jobs>
Run each command you need in the foreground with an explicit `timeout`, and leave the full proof to the runner's gate: a turn that waits on a job holds its turn slot without working. For a run of the heavy-run queue, block on it with `mix gatehouse.heavy wait ID`.
Good: Bash `mix test test/a_test.exs` with timeout 600000
Bad: Bash `mix test` with run_in_background, then `until grep -q "^exit " log; do sleep 5; done`
</long_jobs>
```

The blocks sit in the system prompt, which is constant per role, so they are
part of the cached prefix and cost no tokens per turn after the first. The
loop branch of `lagrange-lane-protocol` (the Harness lines lane
`fewer-tool-calls` wrote, `lagrange-lane-protocol/SKILL.md:102`, `:100`, `:107`) gets the same three
rules and the same examples, so the skill and the prompt teach one thing.

A golden test renders `Prompt.system/0` and compares it with
`packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt`, and
asserts that each of the three blocks holds one `Good:` and one `Bad:` line
and is 3 to 6 lines long between its tags; a skill eval checks the skill gives
the same answer.

### D7. Adherence per turn, per change, and a miss that lasts a week

`Lagrange.Loop.TurnWaits` reads the rules file of D2 and gives
`Stream.figures/2` two more figures per turn:

- `refused_waits`: tool results whose text starts with `turn-waits:`;
- `polls`: Bash calls whose command matches a wait rule (`sleep`, `until`,
  `while-true`, `follow`) and whose result is not a refusal: the polls that got
  through, under `turn_waits: :allow` or a form the rule missed.

Both go into the `turn` event and the `loop_turn` envelope beside D4's.
`mix lagrange.loop metrics --by-change` prints one row per change over the
window: turns, `tools/msg`, `wait`, `refused_waits`, `polls`, each target miss
marked `!`.

Once per UTC day the loop's watch pass reads the last 7 days of `turn` events.
When each of the 7 days holds turns and its `tools/msg` is under 1.4, it opens
one inbox item, `kind: "question"`, `addressee: "orchestrator"`, key
`prompt-adherence:tools-per-message`, whose reason gives the 7 figures and
asks for a revision of the D6 blocks. The key keeps it to one open item; the
person is never the addressee.

The weekly ratchet follows the data: after a week, the tool-wait share and
tools per message become rows of the weekly report's targets file
(`verification/FR-1134`) so `mix gatehouse.metrics --write` can tighten them.

## Reuse record

- The runner's check, its findings and the repair prompt are reused unchanged.
- `mix gatehouse.affected --since` is the existing selection; D1 only names it.
- The settings layer and its env-var pattern (`LAGRANGE_LOOP_SOFT`) carry the new
  hook the way they carry the soft-limit hook.
- `metrics` keeps its day split and its `--json` shape; three keys are added.

## Enforcement

- `coding-loop/FR-480`: `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`
  (fixed text and system prompt) and
  `packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs`
  (the `gate` rule, run as a script with a JSON input).
- `coding-loop/FR-481`: `turn_waits_hook_test.exs` (every rule and the passing
  commands) and `settings_layer_test.exs` (the entry, the tools list, the
  `:allow` setting).
- `coding-loop/FR-482`: `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs`
  over a recorded stream fixture, and `loop_metrics_test.exs` for the columns.
- `coding-loop/FR-483`: `coder_prompt_test.exs` against the golden file
  `test/fixtures/loop/prompts/coder_system.txt`.
- `coding-loop/FR-484`: `stream_cost_test.exs` for the two counts,
  `loop_metrics_test.exs` for `--by-change`, and
  `packages/lagrange_loop/test/lagrange/loop/prompt_adherence_test.exs` for the
  inbox item with injected events and clock.

## Risks

- `mix gatehouse.affected --since HEAD` after an edit to a widely used module
  selects many tests. It is still the tests the diff reaches, a subset of the
  gate's; a turn that exceeds its timeout is stopped as in D2.
- More repair rounds: lint findings now reach the coder one turn later. The
  guardrail in the proposal's Metric watches first-pass share.
- The `result` event's duration keys are the CLI's, not the platform's. When a
  CLI release drops them `tool_wait_ms` is `nil` and the `wait` column shows
  `null`, never a false zero.
- A regex over shell text can be dodged (`sh -c 'sleep 5'`). The rule aims at
  the habit, not at an adversary; the measured loops use the plain forms.

## Open Questions

None. Decided with the owner on 2026-11-16: a friction row per refusal
(`verification/FR-1106`) comes in a later change, once a week of
`refused_waits` shows the volume; `turn_waits: :allow` is the only escape
hatch; the weekly ratchet is added after the first week of data (task 4.2).
