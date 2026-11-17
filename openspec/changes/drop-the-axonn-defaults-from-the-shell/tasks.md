This change is stage 2. It starts only after `let-the-product-word-the-shell`
(stage 1) has landed and Axonn's `take-the-studio-words-from-the-kit` has
landed on the stage 1 pin. Run `mix gatehouse.brief` for the package before
each group, and its test command while iterating. Groups 2 (but 2.4) and 3
need nothing from stage 1 and landed ahead of it with
`take-the-product-name-out-of-the-packages`.

## 1. Remove the defaults and the Axonn parts

- [ ] 1.1 Delete the stage 1 defaults and the fallbacks: `@events` and `label/1`'s Axonn clauses, `placeholder_tails/0`, the Axonn capability rows, the Axonn section titles, `build_label/1`, the slash descriptions, the `/gallery` poster path, and `sentence/2`'s clauses for Axonn kinds (word `run_restored` without "preview"), and the `connected` title. Verify: `FR-413/S2`, `FR-413/S3`, `FR-414` and `FR-415` pass with no value passed. {tokens: 90000}
  Fault-injection: `placeholder_tails/0` is kept as the fallback when the product passes no examples, and then `sentence/2` keeps its `phase_changed` clause.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/product_supplied_test.exs` (`FR-414/S2`) and `packages/lagrange_web_kit/test/lagrange_web/shell/wording_run_event_test.exs` (`FR-413/S2`).
- [ ] 1.2 Cut `subject/1` and `step/1` to the harness sentence of design Decision 1. Verify: `FR-418/S2` passes. {tokens: 50000}
  Fault-injection: `step/1` keeps its `mix compile` row.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/wording_tool_test.exs` (`FR-418/S2`).
- [ ] 1.3 Delete `shell/canvas/agent_presence.ex`, `shell/canvas/agent_cursors.ex`, `shell/live/activity.ex` and their tests, and the `tone/2` delegate. Verify: the kit compiles with `--warnings-as-errors`, and `FR-401/S1` still passes. {tokens: 40000}
  Fault-injection: the `tone/2` delegate is left in place, calling the deleted module.
  Caught-by: the kit's `mix compile --warnings-as-errors`, and `packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs`.
- [ ] 1.4 Run `mix gettext.extract --merge` in the kit. Verify: `FR-416/S3` passes, and the catalogue gate reports the kit fresh. {tokens: 40000}
  Fault-injection: one moved msgid, "Build the app", is left in the `.pot`.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs` (`FR-416/S3`).

## 2. Names and kinds

- [x] 2.1 Rename the six `axonn:*` events to `lagrange:*` and the five `x-axonn-*` headers to `x-lagrange-*` in the files the design's table lists. Delete their rows in `ops/baselines/old_names.tsv`. Verify: `FR-416/S1` and `S2` pass, and `mix precommit` step `source_rules` is green. {tokens: 80000}
  Fault-injection: `ui/dialog.ex` keeps dispatching `axonn:show-modal`, and then `plugs/bind_organization.ex` keeps `x-axonn-binding-error`.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs` (`FR-416/S1` and `S2`), and the `old_names` rule of `source_rules`.
- [x] 2.2 Point the slot route's active health check in `lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex` at `/_lagrange/serving`, and delete its row in `ops/baselines/old_names.tsv`. Verify: `deployment/FR-234/S1` passes in `packages/lagrange_hosting/test/lagrange/hosting/routing/slot_health_route_test.exs`. {tokens: 40000}
  Fault-injection: the route keeps `/_axonn/serving`.
  Caught-by: `packages/lagrange_hosting/test/lagrange/hosting/routing/slot_health_route_test.exs` (`deployment/FR-234/S1`).
- [x] 2.3 Set the reason on the `mcp__axonn__` rows of `ops/baselines/old_names.tsv` to say the read goes once no product but Axonn stores an event under the old name. Verify: `web-shell/FR-416/S4` passes, and `mix precommit` step `source_rules` is green. {tokens: 20000}
  Fault-injection: the narration read for `mcp__axonn__say` is dropped from the transcript.
  Caught-by: `packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs` (`FR-416/S4`).
- [ ] 2.4 Drop `:phase_changed`, `:page_set_bound_raised` and `:dropped_acceptance_test` from `RunEvent`'s `@kinds`, and record the removal in the `engine/FR-391/S3` word list if it names them. Verify: `FR-551/S3` passes, and a transcript test that reads a stored `phase_changed` row with no pipeline declaring it draws "Phase changed". {tokens: 50000}
  Fault-injection: `:phase_changed` stays in `@kinds`.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/pipeline_records_test.exs` (`FR-551/S3`).

## 3. The upgrader

- [x] 3.1 Add `lib/mix/tasks/lagrange_web_kit.upgrade.ex` on `Lagrange.Product.Upgrade.run/4`, with one ref-keyed step at the task 2.1 commit that rewrites the eleven names. Verify: `FR-417/S1` to `S3` pass in `test/mix/tasks/lagrange_web_kit_upgrade_test.exs`, and `mix lagrange.upgrade --dry-run` from a scratch product lists the step. {tokens: 90000}
  Fault-injection: the rule matches any `axonn:` prefix without a word boundary or name list, and then a second run rewrites a file again.
  Caught-by: `packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs` (`FR-417/S2`, then `S3`).
- [x] 3.2 Add a second rule to the same step that rewrites `/_axonn/serving` to `/_lagrange/serving` in `test` and `ops/caddy`. Verify: `web-shell/FR-417/S4` and `S3` pass. {tokens: 40000}
  Fault-injection: the rule also rewrites the cookie `_axonn_passkey`.
  Caught-by: `packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs` (`FR-417/S4`).
- [ ] 3.3 Add the CHANGELOG entry: the removed defaults, the three removed modules, the renamed events and headers, the serving path rewrite with its precondition (the live release answers `/_lagrange/serving`), and the upgrader. In `lagrange_kernel/UPGRADING.md`, mark the `health_uri` row as done by the upgrader. Verify: `mix precommit` passes, then `mix prepush` once on this change's head. {tokens: 25000}
  {no-behavior: changelog and upgrade notes; no logic}
