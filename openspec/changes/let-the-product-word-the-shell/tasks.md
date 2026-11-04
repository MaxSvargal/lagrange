Stage 1 is groups 1 to 3. It changes nothing a product sees and lands
first. Stage 2 is groups 4 to 6. It starts only after Axonn's
`take-the-studio-words-from-the-kit` has landed on the stage 1 pin. Run
`mix gatehouse.brief` for the package before each group, and its test
command while iterating.

## 1. Stage 1: the transcript's hooks

- [ ] 1.1 Add the optional `c:Host.tool_wording/2` to `shell/live/transcript_pane/host.ex`, and ask it first in `Wording.tool_sentence/2`; `nil` or no export falls through to today's `described/2`. Verify: `FR-412/S1` and `FR-412/S3` pass in `test/lagrange_web/shell/wording_tool_test.exs`, and today's wording tests pass unchanged.
- [ ] 1.2 Ask `Panes.label(panes, {:run_event, kind, payload})` first in `Wording.run_sentence/3`, falling through to today's `sentence/2`. Verify: `FR-413/S1` passes in `test/lagrange_web/shell/wording_run_event_test.exs`.
- [ ] 1.3 Rename the transcript turn's `:designer` to `:lane` in `shell/transcript.ex` and `shell/transcript/presenter.ex`, and move `AgentPresence.tone/2` to `LagrangeWeb.Shell.Lanes.tone/2`, leaving `AgentPresence.tone/2` delegating to it until stage 2. Verify: the transcript tests that draw a lane's tone pass, and `rg -n "designer" packages/lagrange_web_kit/lib/lagrange_web/shell/transcript*` is empty.

## 2. Stage 1: the product-supplied attrs

- [ ] 2.1 Make the suggestion action carry its words and event in `shell/suggestions.ex`, with `label/1` and `@events` kept as the fallback for an entry that carries neither. Verify: `FR-414/S1` passes in `test/lagrange_web/shell/product_supplied_test.exs`.
- [ ] 2.2 Add the attrs `examples` (composer), `description` per slash command and `poster_url` on the template, each defaulting to today's value. Verify: `FR-414/S2` to `S4` pass when the test passes the empty value explicitly.
- [ ] 2.3 Add the attrs `capabilities` (`capability_tier.ex`), a title per product section (`settings_layout.ex`) and `build_words` (`waiting.ex`), each defaulting to today's value. Verify: `FR-415/S1` to `S3` pass in `test/lagrange_web/shell/product_supplied_chrome_test.exs` when the test passes the empty value explicitly.

## 3. Stage 1: pipeline-declared kinds

- [ ] 3.1 Add the pipeline-level `records` option to the pipeline DSL and union it in `Pipelines.Read` with the checks' `records`. Verify: `FR-549/S1` and `S2` pass in `packages/lagrange_engine/test/lagrange/engine/pipeline_records_test.exs`.
- [ ] 3.2 Add a CHANGELOG entry to `lagrange_web_kit` and `lagrange_engine` naming each new hook, and saying that stage 2 removes the defaults. Verify: `mix precommit` passes on the kit and the engine.

## 4. Stage 2: remove the defaults and the Axonn parts

- [ ] 4.1 Delete the stage 1 defaults and the fallbacks: `@events` and `label/1`'s Axonn clauses, `placeholder_tails/0`, the Axonn capability rows, the Axonn section titles, `build_label/1`, the slash descriptions, the `/gallery` poster path, and `sentence/2`'s clauses for Axonn kinds (word `run_restored` without "preview"), and the `connected` title. Verify: `FR-413/S2`, `FR-413/S3`, `FR-414` and `FR-415` pass with no value passed.
- [ ] 4.2 Cut `subject/1` and `step/1` to the harness sentence of design Decision 3. Verify: `FR-412/S2` passes.
- [ ] 4.3 Delete `shell/canvas/agent_presence.ex`, `shell/canvas/agent_cursors.ex`, `shell/live/activity.ex` and their tests, and the `tone/2` delegate. Verify: the kit compiles with `--warnings-as-errors`, and `FR-401/S1` still passes.
- [ ] 4.4 Run `mix gettext.extract --merge` in the kit. Verify: `FR-416/S3` passes, and the catalogue gate reports the kit fresh.

## 5. Stage 2: names and kinds

- [ ] 5.1 Rename the six `axonn:*` events to `lagrange:*` and the five `x-axonn-*` headers to `x-lagrange-*` in the files the design's table lists. Delete their rows in `ops/baselines/old_names.tsv`. Verify: `FR-416/S1` and `S2` pass, and `mix precommit` step `source_rules` is green.
- [ ] 5.2 Point the slot route's active health check in `lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex` at `/_lagrange/serving`, and delete its row in `ops/baselines/old_names.tsv`. Verify: `deployment/FR-221/S1` passes in `packages/lagrange_hosting/test/lagrange/hosting/routing/slot_health_route_test.exs`.
- [ ] 5.3 Set the reason on the `mcp__axonn__` rows of `ops/baselines/old_names.tsv` to say the read goes once no product but Axonn stores an event under the old name. Verify: `web-shell/FR-416/S4` passes, and `mix precommit` step `source_rules` is green.
- [ ] 5.4 Drop `:phase_changed`, `:page_set_bound_raised` and `:dropped_acceptance_test` from `RunEvent`'s `@kinds`, and record the removal in the `engine/FR-391/S3` word list if it names them. Verify: `FR-549/S3` passes, and a transcript test that reads a stored `phase_changed` row with no pipeline declaring it draws "Phase changed".

## 6. Stage 2: the upgrader

- [ ] 6.1 Add `lib/mix/tasks/lagrange_web_kit.upgrade.ex` on `Lagrange.Product.Upgrade.run/4`, with one ref-keyed step at the task 5.1 commit that rewrites the eleven names. Verify: `FR-417/S1` to `S3` pass in `test/mix/tasks/lagrange_web_kit_upgrade_test.exs`, and `mix lagrange.upgrade --dry-run` from a scratch product lists the step.
- [ ] 6.2 Add a second rule to the same step that rewrites `/_axonn/serving` to `/_lagrange/serving` in `test` and `ops/caddy`. Verify: `web-shell/FR-417/S4` and `S3` pass.
- [ ] 6.3 Add the stage 2 CHANGELOG entry: the removed defaults, the three removed modules, the renamed events and headers, the serving path rewrite with its precondition (the live release answers `/_lagrange/serving`), and the upgrader. In `lagrange_kernel/UPGRADING.md`, mark the `health_uri` row as done by the upgrader. Verify: `mix precommit` passes, then `mix prepush` once on the stage 2 head.
