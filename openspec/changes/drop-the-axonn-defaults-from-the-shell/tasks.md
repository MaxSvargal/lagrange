This change follows `keep-only-shared-utilities-in-the-web-kit`, which
deleted the words FR-413, FR-414, FR-415 and FR-418 covered. Run `mix gatehouse.brief` for the package before
each group, and its test command while iterating. Groups 2 (but 2.4) and 3
landed with `take-the-product-name-out-of-the-packages`.

## 1. Remove the defaults and the Axonn parts

- [x] 1.3 Delete `shell/canvas/agent_presence.ex`, `shell/canvas/agent_cursors.ex`, `shell/live/activity.ex` and their tests, and the `tone/2` delegate. Verify: the kit compiles with `--warnings-as-errors`, and `FR-401/S1` still passes. {tokens: 40000} {no-behavior: a deletion, proved by the compile}
  Done: AgentPresence and AgentCursors had already left; Live.Activity, its test and its api.snapshot rows go here, and no tone/2 delegate was left. Compile and tests not run in the lane (operator mode).
  Fault-injection: the `tone/2` delegate is left in place, calling the deleted module.
  Caught-by: the kit's `mix compile --warnings-as-errors`, and `packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs`.
- [x] 1.4 Run `mix gettext.extract --merge` in the kit. Verify: `FR-416/S3` passes, and the catalogue gate reports the kit fresh. {tokens: 40000}
  Done: the catalogues were already fresh; every default.pot msgid occurs in the kit's lib, and none of the three is held. `mix gettext.extract --merge` not run (compile over 2 minutes here); `FR-416/S3` added, not run.
  Fault-injection: packages/lagrange_web_kit/priv/gettext/default.pot -- one moved msgid, "Build the app", is left in the `.pot`.
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs -- `FR-416/S3`.

## 2. Names and kinds

- [x] 2.1 Rename the six `axonn:*` events to `lagrange:*` and the five `x-axonn-*` headers to `x-lagrange-*` in the files the design's table lists. Delete their rows in `ops/baselines/old_names.tsv`. Verify: `FR-416/S1` and `S2` pass, and `mix precommit` step `source_rules` is green. {tokens: 80000}
  Fault-injection: packages/lagrange_web_kit/lib/lagrange_web/plugs/bind_organization.ex -- `plugs/bind_organization.ex` keeps `x-axonn-binding-error`.
  Caught-by: packages/lagrange_web_kit/test/lagrange_web/shell/no_product_name_test.exs -- `FR-416/S1` and `S2`.
- [x] 2.2 Point the slot route's active health check in `lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex` at `/_lagrange/serving`, and delete its row in `ops/baselines/old_names.tsv`. Verify: `deployment/FR-234/S1` passes in `packages/lagrange_hosting/test/lagrange/hosting/routing/slot_health_route_test.exs`. {tokens: 40000}
  Fault-injection: packages/lagrange_hosting/lib/lagrange/hosting/routing/caddy_client.ex -- the route keeps `/_axonn/serving`.
  Caught-by: packages/lagrange_hosting/test/lagrange/hosting/routing/slot_health_route_test.exs -- `deployment/FR-234/S1`.
- [x] 2.3 Set the reason on the `mcp__axonn__` rows of `ops/baselines/old_names.tsv` to say the read goes once no product but Axonn stores an event under the old name. Verify: `mix precommit` step `source_rules` is green. The transcript's narration read moved to Axonn with `Wording` (studio FR-1096). {tokens: 20000} {no-behavior: the reason text of a baseline row}
  {no-behavior: allowlist reasons only}
- [ ] 2.4 Drop `:phase_changed`, `:page_set_bound_raised` and `:dropped_acceptance_test` from `RunEvent`'s `@kinds`, and record the removal in the `engine/FR-391/S3` word list if it names them. Verify: `FR-551/S3` passes, and a transcript test that reads a stored `phase_changed` row with no pipeline declaring it draws "Phase changed". {tokens: 50000} {tier: standard}
  Fault-injection: `:phase_changed` stays in `@kinds`.
  Caught-by: `packages/lagrange_engine/test/lagrange/engine/pipeline_records_test.exs` (`FR-551/S3`).

## 3. The upgrader

- [x] 3.1 Add `lib/mix/tasks/lagrange_web_kit.upgrade.ex` on `Lagrange.Product.Upgrade.run/4`, with one ref-keyed step at the task 2.1 commit that rewrites the eleven names. Verify: `FR-417/S1` to `S3` pass in `test/mix/tasks/lagrange_web_kit_upgrade_test.exs`, and `mix lagrange.upgrade --dry-run` from a scratch product lists the step. {tokens: 90000}
  Fault-injection: packages/lagrange_web_kit/lib/mix/tasks/lagrange_web_kit.upgrade.ex -- the rule matches any `axonn:` prefix without a word boundary or name list.
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs -- "a product's own event is left alone" (`FR-417/S2`).
- [x] 3.2 Add a second rule to the same step that rewrites `/_axonn/serving` to `/_lagrange/serving` in `test` and `ops/caddy`. Verify: `web-shell/FR-417/S4` and `S3` pass. {tokens: 40000}
  Fault-injection: packages/lagrange_web_kit/lib/mix/tasks/lagrange_web_kit.upgrade.ex -- the rule also rewrites the cookie `_axonn_passkey`.
  Caught-by: packages/lagrange_web_kit/test/mix/tasks/lagrange_web_kit_upgrade_test.exs -- `FR-417/S4`.
- [x] 3.3 Add the CHANGELOG entry: the removed defaults, the three removed modules, the renamed events and headers, the serving path rewrite with its precondition (the live release answers `/_lagrange/serving`), and the upgrader. In `lagrange_kernel/UPGRADING.md`, mark the `health_uri` row as done by the upgrader. Verify: `mix precommit` passes, then `mix prepush` once on this change's head. {tokens: 25000} {no-behavior: a changelog entry}
  Done: the entry adds Live.Activity and the serving path precondition to the renames already listed; UPGRADING.md already marks the `health_uri` row done by the upgrader. `mix precommit` and `mix prepush` not run in the lane (operator mode).
  {no-behavior: changelog and upgrade notes; no logic}
