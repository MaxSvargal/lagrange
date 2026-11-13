This change is stage 1 only. It changes nothing a product sees and lands
first. Stage 2, which removes the defaults, is the draft change
`drop-the-axonn-defaults-from-the-shell`. Run `mix gatehouse.brief` for
the package before each group, and its test command while iterating.

## 1. The transcript's hooks

- [ ] 1.1 Add the optional `c:Host.tool_wording/2` to `shell/live/transcript_pane/host.ex`, and ask it first in `Wording.tool_sentence/2`; `nil` or no export falls through to today's `described/2`. Verify: `FR-418/S1` and `FR-418/S3` pass in `test/lagrange_web/shell/wording_tool_test.exs`, and today's wording tests pass unchanged. {tokens: 60000}
  Fault-injection: `Wording.tool_sentence/2` ignores the host's answer and always calls `described/2`, and then a `nil` answer is drawn as an empty row.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/wording_tool_test.exs` (`FR-418/S1`, then `FR-418/S3`).
- [ ] 1.2 Ask `Panes.label(panes, {:run_event, kind, payload})` first in `Wording.run_sentence/3`, falling through to today's `sentence/2`. Verify: `FR-413/S1` passes in `test/lagrange_web/shell/wording_run_event_test.exs`. {tokens: 50000}
  Fault-injection: `run_sentence/3` calls `sentence/2` before it asks the panes.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/wording_run_event_test.exs` (`FR-413/S1`).
- [ ] 1.3 Rename the transcript turn's `:designer` to `:lane` in `shell/transcript.ex` and `shell/transcript/presenter.ex`, and move `AgentPresence.tone/2` to `LagrangeWeb.Shell.Lanes.tone/2`, leaving `AgentPresence.tone/2` delegating to it until stage 2. Verify: the transcript tests that draw a lane's tone pass, and `rg -n "designer" packages/lagrange_web_kit/lib/lagrange_web/shell/transcript*` is empty. {tokens: 60000}
  Fault-injection: the presenter keeps reading the turn's `:designer` key, and then `Lanes.tone/2` returns the neutral tone for every lane.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/transcript/revision_and_lane_words_test.exs`.

## 2. The product-supplied attrs

- [ ] 2.1 Make the suggestion action carry its words and event in `shell/suggestions.ex`, with `label/1` and `@events` kept as the fallback for an entry that carries neither. Verify: `FR-414/S1` passes in `test/lagrange_web/shell/product_supplied_test.exs`. {tokens: 60000}
  Fault-injection: the action sends the fallback event from `@events` even when it carries its own.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/product_supplied_test.exs` (`FR-414/S1`).
- [ ] 2.2 Add the attrs `examples` (composer), `description` per slash command and `poster_url` on the template, each defaulting to today's value. Verify: `FR-414/S2` to `S4` pass when the test passes the empty value explicitly. {tokens: 80000}
  Fault-injection: each attr treats the empty value as unset and falls back to today's value.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/product_supplied_test.exs` (`FR-414/S2` to `S4`).
- [ ] 2.3 Add the attrs `capabilities` (`capability_tier.ex`), a title per product section (`settings_layout.ex`) and `build_words` (`waiting.ex`), each defaulting to today's value. Verify: `FR-415/S1` to `S3` pass in `test/lagrange_web/shell/product_supplied_chrome_test.exs` when the test passes the empty value explicitly. {tokens: 80000}
  Fault-injection: the settings layout titles a product section from its own table and ignores the title passed with it, and then `build_words` falls back when it is empty.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/product_supplied_chrome_test.exs` (`FR-415/S1` to `S3`).

## 3. Pipeline-declared kinds

- [ ] 3.1 Add the pipeline-level `records` option to the pipeline DSL and union it in `Pipelines.Read` with the checks' `records`. Verify: `FR-551/S1` and `S2` pass in `packages/lagrange_engine/test/lagrange/engine/pipeline_records_test.exs`. {tokens: 70000}
  Fault-injection: `Pipelines.Read` unions only the checks' `records`, and then `DeclaredKind` accepts an undeclared kind.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/pipeline_records_test.exs` (`FR-551/S1` and `S2`).
- [ ] 3.2 Add a CHANGELOG entry to `lagrange_web_kit` and `lagrange_engine` naming each new hook, and saying that the stage 2 change removes the defaults. Verify: `mix precommit` passes on the kit and the engine. {tokens: 15000}
  {no-behavior: changelog text; no logic}
