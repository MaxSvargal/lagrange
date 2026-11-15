## 1. The coder's rule

- [ ] 1.1 Write `coding-loop/FR-480/S1` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`; red on the base, whose system prompt says to wait for a completion notice and whose fixed text names no affected tests. Then change `RolePrompt`'s coder `@stop` lines and `Prompt`'s `@system` (design D1). Verify S1 and the rest of `coder_prompt_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex -- keep "run the commit gate" in the coder's stop lines
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs -- the fixed text names `mix precommit`
- [ ] 1.2 Add the "Runner commits" branch to the Gates section of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md` (design D1) and one eval in `evals/evals.json` whose prompt is a coder turn after an edit and whose expectations are `mix gatehouse.affected --since HEAD` and no `mix precommit`. Verify the skill keeps `mix precommit` for lanes. {no-behavior: skill text and eval} {tokens: 20000}

## 2. The settings rule

- [ ] 2.1 Write `coding-loop/FR-480/S2`, `FR-480/S3` and `coding-loop/FR-481/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs`, each running the script with a JSON input on stdin; red while the script is missing. Then add `packages/lagrange_loop/priv/hooks/turn-waits.sh` with the rules of design D2. Verify S1 to S4 and FR-480/S2, S3. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/priv/hooks/turn-waits.sh -- match `sleep` anywhere in the command, not only as a command word
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs -- `grep -n sleep lib/a.ex` is refused
- [ ] 2.2 After 2.1, write `coding-loop/FR-481/S5` first in `packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs`, plus a default case that asserts the `PreToolUse` entry and no Monitor in the tools; red on the base. Then add `turn_waits:` to `Config` (default `:deny`), the `PreToolUse` entry to `Prompt.settings`, `LAGRANGE_LOOP_TURN_HOOK` to `Agent.Cli`'s env and the Monitor switch to `RolePrompt.tools/1`. Verify S5, the default case and `coding-loop/FR-053/S8`. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- add the `PreToolUse` entry whatever `turn_waits` says
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs -- the `:allow` layer holds a `PreToolUse` entry

## 3. The figures

- [ ] 3.1 Write `coding-loop/FR-482/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs` over a new fixture in `packages/lagrange_loop/test/fixtures/loop/streams/`; red while `Stream.figures/2` has no `tool_wait_ms`. Then add the two figures (design D4) and record them in `Runner.record_turn/6` and the `loop_turn` envelope. Verify S1, S2 and `recorded_stream_test.exs`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- return 0 for `tool_wait_ms` when `duration_api_ms` is missing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs -- S2 reads 0, not `nil`
- [ ] 3.2 After 3.1, write `coding-loop/FR-482/S3` first in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`; red while `metrics` has no `wait` column. Then add the three columns, their targets and the `!` mark to `Status.metrics/1` and its printer (design D5). Verify S3 and `coding-loop/FR-275/S1`, `S2`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- divide by the day's turn count instead of the sum of `tool_messages`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs -- `tools/msg` reads 5.0, not 1.25

## 4. Measure

- [ ] 4.1 A week after the release reaches dev1, run `mix lagrange.loop metrics --days 7` there and record `wait`, `tools/msg` and `cache/task` against the proposal's Metric and its first-pass guardrail in `docs/agents/measurements.md` with `MEASURED <date>`. {no-behavior: measurement only} {tokens: 10000}

## 5. Gates

- [ ] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-waiting-inside-a-coder-turn --strict`. Verify each exits 0. {no-behavior: gate runs} {tokens: 15000}
