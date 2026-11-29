## Why

The engine states one rule for the harness's output and breaks it in five
modules. `Lagrange.Engine.Roles.Model.Harness.Wire` says it is "the one
place above `Lagrange.Engine.Harness` that knows what a harness's JSON
keys mean" and that "every vendor-key read is a named function here"
(`packages/lagrange_engine/lib/lagrange/engine/roles/model/harness/wire.ex:2-8`).
`Lagrange.Engine.Harness.Event` repeats it: read `raw` "through `Wire`
... rather than indexing it at the point of use"
(`packages/lagrange_engine/lib/lagrange/engine/harness/event.ex:13-15`).

Yet about 30 vendor-key reads sit outside `Wire` (MEASURED 2026-11-24):

- `Roles.Model.Prose` matches `"stream_event"`, `"content_block_start"`,
  `"content_block_delta"`, `"tool_use"`, `"text_delta"` and
  `"thinking_delta"` itself
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model/prose.ex:288-345`,
  `packages/lagrange_engine/lib/lagrange/engine/roles/model/prose.ex:462-469`), 10 reads;
- `Roles.Model.ReplySummary` matches the same stream keys plus
  `"input_json_delta"`, `"partial_json"` and `"content_block_stop"`
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model/reply_summary.ex:55-125`), 6 reads;
- `Lagrange.Engine.Account` reads `"usage"`, `"input_tokens"`,
  `"cache_read_input_tokens"`, `"total_cost_usd"`, `"num_turns"`,
  `"message"`, `"content"` and `"tool_use"`
  (`packages/lagrange_engine/lib/lagrange/engine/account.ex:117-155`), 12 reads;
- `Roles.Model` matches `%{"type" => "result", "subtype" =>
  "error_max_budget_usd"}` to park a run at its budget
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:371-372`);
- `Roles.Model.ToolCalls` reads `"cwd"` off the init line
  (`packages/lagrange_engine/lib/lagrange/engine/roles/model/tool_calls.ex:251`).

The siblings do it right: `ToolCalls.absorb` and `SubAgents.absorb` hand
the raw line to `Harness.tool_events/1` and `Harness.sub_agent_turns/1`.
A vendor renaming a stream key today breaks a transcript in `Prose`, a
schema summary in `ReplySummary` and the stage account in `Account`, and
`Wire`'s tests (`packages/lagrange_model_access/test/lagrange/engine/roles/model/harness_wire_test.exs`)
cover none of the three.

## What Changes

- **`Wire` names each of those reads** as a function: the stream block a
  line opens, extends or closes; the tool uses and message id of an
  assistant line; the figures of a result line; whether a result line is
  the budget cap; the working directory of an init line.
- **`Prose`, `ReplySummary`, `Account`, `Roles.Model` and `ToolCalls`
  call those functions** and match on their answers, never on a vendor
  key. Their outputs stay byte for byte what they are.

## Non-Goals

- No behaviour change: same transcript rows, same summary text, same
  `:record_account` arguments, same budget park.
- Moving the stream parsing behind `Lagrange.Engine.Harness` callbacks.
  `Harness` already has 37 callbacks; this change keeps the reads above
  the port, in `Wire`, as its moduledoc says.
- `Lagrange.ModelAccess.Cli.Events.extract_usage/1`, which reads the same
  usage keys for the ledger in another package. The engine does not
  depend on model access; merging the two is a follow-up once `Wire`
  owns the engine's reads.
- `Roles.Model.Harness.Wire` moving out of `roles/model/`.

## Metric

- Vendor-key reads on a harness line outside `Wire` in
  `packages/lagrange_engine/lib`: about 30 today in 5 modules; target 0.

## Impact

- `packages/lagrange_engine`: `roles/model/harness/wire.ex` gains about
  seven public functions (the module is `tier: :public`, so
  `api.snapshot` gains their lines); `roles/model/prose.ex`,
  `roles/model/reply_summary.ex`, `account.ex`, `roles/model.ex`,
  `roles/model/tool_calls.ex` change their reads only.
- Tests: two new characterization files in the engine first, then new
  `Wire` cases in `harness_wire_test.exs`.
- No other package changes. No product names any of the changed
  private functions.
