## Why

A coder turn of the loop spends most of its wall time waiting for tools, not
thinking. MEASURED 2026-11-16 on dev1 over the 40 newest coder transcripts
(`~/.claude/projects/*/*.jsonl`, deduplicated by message id):

- 79% of turn wall time is tool wait: 30.9 h of tool wait against 8.0 h of
  model time. 219 calls over 60 s hold 25.2 h.
- `mix precommit` inside the turn holds 4.9 h in 24 calls. The runner runs the
  same gate again after the turn: `Lagrange.Loop.Runner` grades each turn with
  `Lagrange.Loop.Gate.check/4` (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:101`,
  `:1060`), `plan_run.ex:184` does the same for a plan, both with
  `config[:gate]`, default `"precommit"` (`packages/lagrange_loop/lib/lagrange/loop/config.ex:50`).
  The coder runs it because `lagrange-lane-protocol` tells every role to
  (`packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md:55`,
  `:72`).
- Polling loops (`until [ -s ...`, `for i in $(seq 1 N)`, `until grep -q "^exit "`,
  `sleep 5; for ...`) hold about 6 h: 108 Bash calls and 36 Monitor calls
  with an until, for or sleep loop. The system prompt already says to wait for
  a completion notice rather than poll
  (`packages/lagrange_loop/lib/lagrange/loop/prompt.ex:20`); the coder polls
  anyway.
- 76 calls were backgrounded on purpose and 7 more when they hit their timeout;
  many were then polled.
- Tool calls per tool-using message: 1.06; only 6% of messages batch more than
  one call. Cache reads are 82k tokens per message (120M of 123M input-side
  tokens), so every round trip re-reads about 82k tokens.

Why polling: a headless turn has no way to block on a background job.
MEASURED 2026-11-16 on the same 40 transcripts: 122 task notices were queued,
91 reached the model as an attachment of its next tool round, and 31 (25%)
never reached it, because the turn ended first. The coder's tools
(`Read,Edit,Write,Bash,Grep,Glob,Skill,Monitor,TaskStop`,
`packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex:32`) hold no tool that
waits on a CLI job by its id. The platform's wait-by-id command,
`mix gatehouse.heavy wait ID` (`testing/FR-1240`), covers runs of the
heavy-run queue only, and the coder's prompt never names it. A notice only
arrives when the model calls some tool, so "wait for the notice" turns into a
poll.

A waiting turn holds one of the host's 8 turn seats and burns CPU on a gate the
runner repeats.

## What Changes

- **The coder runs no commit gate in its turn** (`coding-loop/FR-480`). In a
  turn whose prompt says the runner commits each task, the coder runs
  `mix format` and the tests its diff reaches, `mix gatehouse.affected --since HEAD`,
  and ends the turn. The runner's check after the turn is the one proof, and
  its findings come back as the next turn's input, as `coding-loop/FR-003` and
  `coding-loop/FR-004` already do. The coder's fixed text, the system prompt and
  `lagrange-lane-protocol` say so; the loop's settings layer refuses
  `mix precommit` and `mix prepush` in a coder turn and names the command to
  run instead.
- **The coder's prompt teaches the three rules by example** (`coding-loop/FR-483`).
  The tool-use part of the system prompt and the loop branch of
  `lagrange-lane-protocol` are rewritten in current Anthropic prompting
  practice: each rule says what to do, gives its reason in one clause (a turn
  is billed per call on the cached prefix; waiting holds a turn slot) and
  shows one good and one bad example of 3 to 6 lines. Parallel calls get their
  own `<use_parallel_tool_calls>` block. A golden test keeps the rendered
  prompt and its examples.
- **The loop's settings layer refuses waiting shells, and each refusal teaches**
  (`coding-loop/FR-481`). A `PreToolUse` rule on Bash refuses a `sleep`, an
  `until` loop, a `while true` loop, a `tail -f` and a call with
  `run_in_background`. Each refusal is one line that names the allowed
  alternative: the foreground command with an explicit `timeout`, the runner's
  gate after the turn, or `mix gatehouse.heavy wait ID` for a run of the
  heavy-run queue, so the coder corrects course in the same turn. Monitor
  leaves the coder's tools. A job the harness backgrounded on
  its timeout is stopped with TaskStop and named in the closing note.
- **Each turn records its wait and its batching** (`coding-loop/FR-482`). The
  `turn` event and its `loop_turn` envelope gain `tool_wait_ms` (the `result`
  event's `duration_ms` less `duration_api_ms`) and `tool_messages` (the model
  calls that hold a tool call). `mix lagrange.loop metrics` prints per day the
  tool-wait share of turn time, the tool calls per tool-using message and the
  cache-read tokens per closed task, each against its target.
- **Adherence is counted, and a lasting miss goes to the orchestrator**
  (`coding-loop/FR-484`). Each turn also records `refused_waits` (calls the rule
  refused) and `polls` (poll-shaped calls that ran). `metrics --by-change`
  prints one adherence row per change. When `tools/msg` stays under its target
  for 7 days in a row, the loop opens one inbox item to the orchestrator, not
  the person, to revise the prompt.

## Non-Goals

- A new wait-by-id command. `mix gatehouse.heavy wait ID` is the platform's
  one; with no background job in the turn there is nothing else to wait on
  (design D3).
- The runner's gate, its steps and its repair rounds (`coding-loop/FR-003`,
  `coding-loop/FR-004`).
- Lanes and orchestrator sessions: they keep running `mix precommit`.
- Polling by the orchestrator or by host roles.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: adds `coding-loop/FR-480` to `coding-loop/FR-484`.

## Consumers

- Lagrange: `packages/lagrange_loop`, app lagrange_loop (`Lagrange.Loop.Prompt`, `Lagrange.Loop.RolePrompt`,
  `Lagrange.Loop.Agent.Cli`, `Lagrange.Loop.Agent.Stream`, `Lagrange.Loop.Runner`,
  `Lagrange.Loop.Status`, `Lagrange.Loop.Config`), and `packages/gatehouse_openspec`
  (the `lagrange-lane-protocol` skill).
- Axonn, Reelsberry, RESHER: no edit; their loop coders follow the new rules
  once they take the release.

Cost: a coder no longer sees a lint or a slow test red inside its turn; the
runner's check finds it, and the fix costs one repair turn.
Escape hatch: `loop: [turn_waits: :allow]` drops the refusals of
`coding-loop/FR-480` and `coding-loop/FR-481` and gives Monitor back.

## Impact

`packages/lagrange_loop`: the settings layer, one hook script and its patterns
file under `priv/`, the coder's system prompt and fixed text, the turn figures,
`metrics` and one inbox rule. `packages/gatehouse_openspec`:
the skill text. No data shape changes; the new event keys are additive.

## Metric

From `mix lagrange.loop metrics` on dev1 over a week of coder turns:

- tool-wait share of turn wall time: target under 40%, from 79%;
- tool calls per tool-using message: target at least 1.4, from 1.06;
- cache-read tokens per closed task: recorded, no target until two weeks give a
  base;
- polls that got through: target 0 under the default `turn_waits`.

After the first week of data the tool-wait share and tools per message join
the weekly report's ratcheted targets (`verification/FR-1134`, task 4.2).

Guardrail: the first-pass share of closed tasks (`first_pass` of the `closed`
event) falls by no more than 10 points against the two weeks before the
release.
