## 1. The turn ends at its own tests (`coding-loop/FR-2069`, `coding-loop/FR-2066`, `coding-loop/FR-2067`, `coding-loop/FR-2068`)

- [x] 1.1 Write `coding-loop/FR-2069/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs`, with no `task_gate:` setting (`gate_default: true`); both are red on the base, whose default is `:sync`. Then default `task_gate:` to `:async` in `Lagrange.Loop.Config`, drop the `.gatehouse.exs` line, give the answer path's state its `guard`, and pin `:sync` in `Lagrange.Loop.Case.repo!/3` for a case that names no mode (design D1). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/runner_task_gate_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex:94 -- `task_gate:` default set back to `:sync`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs:66 -- `coding-loop/FR-2069/S1` (no `task_gate_started`) and :182 `coding-loop/FR-2069/S2` (`:sync`, not `:async`)
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex:5406 -- the answer path's state without `guard`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/answer_worktree_test.exs:54 -- every answered run under the default gate raised `KeyError` on `:guard`
- [x] 1.2 Write `coding-loop/FR-2066/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs`; red on the base, which lets `mix gatehouse.heavy wait` run and names it in three refusals. Then add the `gate-poll` rule, reword the `until`, `while-true` and `sleep` refusals, the two lines of `Prompt`'s system prompt and its golden file, and the runner-commits branch of `lagrange-lane-protocol` (design D2). {tokens: 20000}
  Verify: `turn_waits_hook_test.exs`, `platform_only_rules_test.exs`, `coder_prompt_test.exs` and `packages/gatehouse_openspec/test/gatehouse/open_spec/lane_protocol_blocked_test.exs` green.
  Fault-injection: packages/lagrange_loop/priv/hooks/turn-waits.rules:8 -- the `gate-poll` ERE cut to `gatehouse\.(passed)`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/turn_waits_hook_test.exs:104 -- `coding-loop/FR-2066/S1` (`mix gatehouse.heavy wait 41` ran)
- [x] 1.3 Write `coding-loop/FR-2067/S1` first in `runner_task_gate_test.exs`; red on the base, which cuts the failure to one 300-character line. Then add `Prompt.red_commit/3` and use it in the runner's `gate_reds/4` (design D3). {tokens: 20000}
  Verify: `runner_task_gate_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prompt.ex:542 -- the red finding flattened to one line cut at 300 characters
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runner_task_gate_test.exs:233 -- `coding-loop/FR-2067/S1` (no line break after the test name)
- [x] 1.4 Write `coding-loop/FR-2068/S1` first in `packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs` and change `coding-loop/FR-1650/S2` to the fixed cap; red on the base, which has no `first_edit_round` and derives 10 at a 100k budget. Then fix `idle_rounds:` at 22, add `first_edit_round` to `Stream.figures/2` and the `turn` event, and hotfix `coding-loop/FR-1650` in `make-coder-sessions-cheap-and-quiet` (design D4). {tokens: 15000}
  Verify: `cheap_sessions_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:241 -- `first_edit_round` returns the 0-based index
  Caught-by: packages/lagrange_loop/test/lagrange/loop/cheap_sessions_test.exs:40 -- `coding-loop/FR-2068/S1` (2, not 3)

## 2. Gates and measurement

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix format`, the `lagrange_loop` suite against the base's failures, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate end-a-coder-turn-at-its-own-tests --strict`. Verify each exits 0 or fails only as the base does. {after: 1.4} {tokens: 10000}
- [ ] 2.2 {needs: person} {no-behavior: measurement on a loop host} A week after the release reaches 178, run `mix lagrange.loop metrics --days 7` and `metrics --by-change` for RESHER and record `wait`, the `red_agent` gate hours, `no_edit` over `turns` and the p90 of `first_edit_round` against design.md's table in `docs/agents/measurements.md` with `MEASURED <date>`. {after: 2.1} {tokens: 8000} {tier: standard}

## 3. Follow-up

- [ ] 3.1 Delete `task_gate: :sync` and the in-slot gate after a coder turn: for each of the 92 tests that fail without it (design D1), supersede its requirement or move it off the slot in a change of its own, then drop the `:sync` pin of `Lagrange.Loop.Case.repo!/3`. {after: 2.1} {tokens: 120000}
