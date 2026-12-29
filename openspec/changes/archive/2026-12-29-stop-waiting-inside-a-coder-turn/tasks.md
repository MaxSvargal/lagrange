## 1. The coder's rule

- [x] 1.1 Write `coding-loop/FR-480/S1` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs`; red on the base, whose system prompt says to wait for a completion notice and whose fixed text names no affected tests. Then change `RolePrompt`'s coder `@stop` lines and `Prompt`'s `@system` (design D1). Verify S1 and the rest of `coder_prompt_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/role_prompt.ex -- the closing-note stop line got "run `mix precommit`," back after the affected-tests clause
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs:175 -- "the coder's prompt names the affected tests and leaves the gate to the runner" (refute `mix precommit`)
- [x] 1.2 After 1.1, write `coding-loop/FR-483/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs` with the golden file `packages/lagrange_loop/test/fixtures/loop/prompts/coder_system.txt` holding design D6's text; red on the base, which holds no tagged block. Then replace the last sentence of `Prompt`'s `@system` with the three blocks of D6. Verify S1, S2 and `prompt_budget_test.exs`. {tokens: 30000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- the `Bad:` line of `<long_jobs>` dropped from `@system`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/coder_prompt_test.exs:189 -- "the system prompt holds the three tagged blocks, each with its example pair" (`long_jobs` has no `Bad:` line; the golden test at :184 is red too)
- [x] 1.3 After 1.2, add the "Runner commits" branch to the Gates section of `packages/gatehouse_openspec/priv/claude_plugin/skills/lagrange-lane-protocol/SKILL.md` (design D1) and rewrite its loop wait lines (`SKILL.md:99`, `:100`, `:107`) into the three rules and examples of design D6. Add one eval in `evals/evals.json` whose prompt is a coder turn after an edit and whose expectations are one message for independent reads, `mix gatehouse.affected --since HEAD` and no `mix precommit`. Verify the skill keeps `mix precommit` for lanes. {no-behavior: skill text and eval} {tokens: 25000}

## 2. The settings rule

- [x] 2.1 Write `coding-loop/FR-480/S2`, `FR-480/S3` and `coding-loop/FR-481/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs`, each running the script with a JSON input on stdin; red while the script is missing. Then add `packages/lagrange_loop/priv/hooks/turn-waits.rules` and `turn-waits.sh` with the rules and one-line reasons of design D2. Verify S1 to S4 and FR-480/S2, S3. {tokens: 50000}
  Fault-injection: packages/lagrange_loop/priv/hooks/turn-waits.rules -- the `sleep` rule's ERE cut to `sleep`, so it matches the word anywhere in the command, not only as a command word
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs:95 -- "the words inside arguments and quotes pass, and so does a while read loop" (`grep -n sleep lib/a.ex` is refused)
- [x] 2.2 After 2.1, write `coding-loop/FR-481/S5` first in `packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs`, plus a default case that asserts the `PreToolUse` entry and no Monitor in the tools; red on the base. Then add `turn_waits:` to `Config` (default `:deny`), the `PreToolUse` entry to `Prompt.settings`, `LAGRANGE_LOOP_TURN_HOOK` to `Agent.Cli`'s env and the Monitor switch to `RolePrompt.tools/1`. Verify S5, the default case and `coding-loop/FR-053/S8`. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex -- `settings/1` tests `turn_waits` against an atom it never holds, so the `PreToolUse` entry is added whatever `turn_waits` says
  Caught-by: packages/lagrange_loop/test/lagrange/loop/settings_layer_test.exs:51 -- "turn_waits: :allow leaves the PreToolUse entry out and gives Monitor back" (the `:allow` layer holds a `PreToolUse` entry)

## 3. The figures

- [x] 3.1 Write `coding-loop/FR-482/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs` over a new fixture in `packages/lagrange_loop/test/fixtures/loop/streams/`; red while `Stream.figures/2` has no `tool_wait_ms`. Then add the two figures (design D4) and record them in `Runner.record_turn/6` and the `loop_turn` envelope. Verify S1, S2 and `recorded_stream_test.exs`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- `tool_wait/1` returns 0 when `duration_api_ms` is missing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs:191 -- "a stream with no duration_api_ms records no tool wait, not 0" (S2 reads 0, not `nil`)
- [x] 3.2 After 3.1, write `coding-loop/FR-482/S3` first in `packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs`; red while `metrics` has no `wait` column. Then add the three columns, their targets and the `!` mark to `Status.metrics/1` and its printer (design D5). Verify S3 and `coding-loop/FR-275/S1`, `S2`. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/status.ex -- `adherence/1` divides the tool calls by the day's turn count instead of the sum of `tool_messages`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/loop_metrics_test.exs:151 -- "a day's wait and batching against the targets" (`tools_per_message` reads 5.0, not 1.25)

- [x] 3.3 After 3.2, write `coding-loop/FR-484/S1` first in `stream_cost_test.exs` over a new fixture, and `FR-484/S2` in `loop_metrics_test.exs`; red while no `refused_waits` exists. Then add `Lagrange.Loop.TurnWaits` over the rules file of 2.1, the two counts in `Stream.figures/2`, the turn event and envelope, and `metrics --by-change` (design D7). Verify S1, S2 and FR-482/S1. {tokens: 45000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/turn_waits.ex -- `counts/1` counts a wait command as a poll whether or not its result is a refusal
  Caught-by: packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs:207 -- "a turn counts its refused waits and the polls that ran" (`polls` reads 2, not 1)
- [x] 3.4 After 3.3, write `coding-loop/FR-484/S3` and `S4` first in `packages/lagrange_loop/test/lagrange/loop/prompt_adherence_test.exs` with injected events and clock; red while no daily pass opens the item. Then add the daily pass to the loop's watch and the inbox item of design D7. Verify S3, S4 and `watch_orphan_test.exs`. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `prompt_adherence/2` opens the `prompt-adherence:tools-per-message` item with `addressee: "person"`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prompt_adherence_test.exs:42 -- "a week under target asks the orchestrator once" (the item's addressee reads `person`, not `orchestrator`)

## 4. Measure

- [x] 4.1 A week after the release reaches dev1, run `mix lagrange.loop metrics --days 7` there and record `wait`, `tools/msg` and `cache/task` against the proposal's Metric and its first-pass guardrail in `docs/agents/measurements.md` with `MEASURED <date>`. {no-behavior: measurement only} {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
- [x] 4.2 After 4.1, add `loop_tool_wait_share` (lower, 40) and `loop_tools_per_message` (higher, 1.4) to the weekly report's figures and its targets file (`verification/FR-1134`), from the `loop_turn` envelope, so `mix gatehouse.metrics --write` ratchets them; write its test first in `packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs`, red while the report has no such row. Verify it and the report's other tests. {tokens: 35000}
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/metrics/targets.ex -- read `loop_tools_per_message` as lower-is-better
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/metrics_test.exs -- 1.2 tools per message reads as meeting the 1.4 target

## 5. Gates

- [x] 5.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate stop-waiting-inside-a-coder-turn --strict`. Verify each exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
