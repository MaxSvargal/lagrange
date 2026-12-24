## 1. Pin the behaviour first

- [ ] 1.1 Write `packages/lagrange_engine/test/lagrange/engine/roles/model/prose_test.exs` on today's code: recorded stream lines (a text block, a thinking block, a `tool_use` block start, an `assistant` line holding a `tool_use`) fed through `Prose.absorb/5` into an ETS table emit the `:model_output` rows of today, in today's order and with today's `block` and `phase` (D3). Verify: `cd packages/lagrange_engine && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/roles/model` green. {tokens: 35000}
  Fault-injection plan: make `delta_block/1` answer `"text"` for a `thinking_delta`; the test fails on the thinking row's block.
- [ ] 1.2 Write `packages/lagrange_engine/test/lagrange/engine/account_test.exs` on today's code: `Account.from_lines/1` over a recorded invocation (two assistant lines sharing one message id, three `tool_use`s with one `StructuredOutput`, a result line with usage and `total_cost_usd`) answers today's map, and over lines with no result line answers `reported: false`; and a `Roles.Model` call whose events end in `subtype: "error_max_budget_usd"` parks the run on `:run_budget` (D3). Verify as in 1.1 with `test/lagrange/engine/account_test.exs`. {tokens: 35000}
  Fault-injection plan: drop the `uniq_by` on message id in `assistant_messages/1`; the test fails on `assistant_messages: 1`.

## 2. Name the reads in Wire

- [ ] 2.1 Add `stream_step/1`, `assistant?/1`, `message_id/1`, `tool_uses/1`, `figures/1`, `budget_capped?/1` and `cwd/1` to `Lagrange.Engine.Roles.Model.Harness.Wire` by D1, each with cases in `packages/lagrange_model_access/test/lagrange/engine/roles/model/harness_wire_test.exs` on a raw map and on its decoded `Event`. Verify: `cd packages/lagrange_model_access && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/roles/model/harness_wire_test.exs` green, and `mix gatehouse.api --write lagrange_engine` adds only these seven lines to `packages/lagrange_engine/api.snapshot`, with one `## Unreleased` line naming them in `packages/lagrange_engine/CHANGELOG.md`. {tokens: 30000}
  Fault-injection plan: have `stream_step/1` answer `nil` for `content_block_stop`; the new close case fails.

## 3. Move each consumer onto Wire

- [ ] 3.1 Rewrite `Prose.boundary/5`, `delta_block/1` and `mark_opened/2` and `ReplySummary.feed/2` and `block_start?/1` to match `Wire.stream_step/1` and `Wire.tool_uses/1` (D2). Verify: 1.1's test and `reply_summary_test.exs` green unchanged, and `grep -c '"stream_event"\|"content_block' packages/lagrange_engine/lib/lagrange/engine/roles/model/prose.ex packages/lagrange_engine/lib/lagrange/engine/roles/model/reply_summary.ex` prints 0 for both. {tokens: 40000}
  Fault-injection plan: swap `:open` and `:close` handling in `ReplySummary`; `reply_summary_test.exs` "a second call draws only what extends" fails.
- [ ] 3.2 Rewrite `Account.from_lines/1`, `assistant_messages/1` and `tool_uses/1` on `Wire.assistant?/1`, `Wire.message_id/1`, `Wire.tool_uses/1` and `Wire.figures/1`; `Roles.Model.at_ceiling?/1` on `Wire.budget_capped?/1`; `ToolCalls.remember_root/2` on `Wire.cwd/1`. Verify: 1.2's test green unchanged, `cd packages/lagrange_model_access && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/engine/roles/model/tool_calls_test.exs` green, and the engine suite green. {tokens: 35000}
  Fault-injection plan: have `Wire.figures/1` read `cache_creation_input_tokens` into `cache_read_tokens`; 1.2's test fails.
  Oracle: `git grep -n '%{"type" =>' -- packages/lagrange_engine/lib/lagrange/engine/roles packages/lagrange_engine/lib/lagrange/engine/account.ex` lists no harness line match outside `roles/model/harness/wire.ex`.

## 4. Gates

- [ ] 4.1 Record the count of vendor-key reads outside `Wire` (target 0) as a `MEASURED` row in this change's design.md. Run `mix gatehouse.openspec.task_commit read-every-harness-key-through-the-wire --ticked` and `openspec validate read-every-harness-key-through-the-wire --strict`. Verify both exit 0. {no-behavior: a measurement and gate runs} {tier: standard}
