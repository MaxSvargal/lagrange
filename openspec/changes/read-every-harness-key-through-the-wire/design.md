## Context

A harness writes one JSON object per line. `Lagrange.Engine.Harness`
decodes a line into a `Lagrange.Engine.Harness.Event` (`kind`,
`subtype`, `raw`), and `Lagrange.Engine.Roles.Model.Harness.Wire`
(`tier: :public`, 231 lines) is meant to be the only reader of `raw`'s
vendor keys above the port. Two consumers follow that rule by handing the
raw line to a `Harness` callback (`ToolCalls` to `Harness.tool_events/1`,
`SubAgents` to `Harness.sub_agent_turns/1`); five read keys themselves.

## Evidence (MEASURED 2026-11-24)

On `origin/main` 526adf831. A "read" is one vendor string key matched or
indexed on a harness line (`grep -c '%{"[a-z_]*" =>\|\["[a-z_]*"\]'`,
less the reads on the platform's own maps).

| Module | Lines | Vendor-key reads | Keys | Direct test |
|---|---|---|---|---|
| `Roles.Model.Prose` | 288-345, 462-469 | 10 | `type`, `event`, `stream_event`, `content_block_start`, `content_block_delta`, `content_block`, `tool_use`, `assistant`, `message`, `content`, `index`, `delta`, `text_delta`, `thinking_delta` | none |
| `Roles.Model.ReplySummary` | 55-125 | 6 | `stream_event`, `content_block_start`, `content_block_delta`, `content_block_stop`, `input_json_delta`, `partial_json`, `tool_use`, `name`, `index` | `reply_summary_test.exs`, 4 tests |
| `Lagrange.Engine.Account` | 117-155 | 12 | `usage`, `input_tokens`, `output_tokens`, `cache_read_input_tokens`, `cache_creation_input_tokens`, `total_cost_usd`, `num_turns`, `duration_ms`, `session_id`, `type`, `message`, `id`, `content`, `tool_use`, `name` | none |
| `Roles.Model` | 371-372 | 1 | `type`, `subtype`, `error_max_budget_usd` | none |
| `Roles.Model.ToolCalls` | 251 | 1 | `cwd` | `tool_calls_test.exs` (model access) |

- `Wire` today: 14 public functions in 17 heads (`decode`, `event`, `raw`,
  `subtype`, `init?`, `init`, `result`, `raw_result`, `failed?`,
  `permission_denials`, `account`, `reply_text`, `session_id`,
  `model_ref`), tested in
  `packages/lagrange_model_access/test/lagrange/engine/roles/model/harness_wire_test.exs`.
- `Lagrange.ModelAccess.Cli.Events.extract_usage/1`
  (`packages/lagrange_model_access/lib/lagrange/model_access/cli/events.ex:766`)
  reads the same usage keys as `Account`; out of scope (proposal Non-Goals).
- `Account.from_lines/1` and `Account.record/3` are called from
  `packages/lagrange_engine/lib/lagrange/engine/roles/model.ex:330` and
  `packages/lagrange_engine/lib/lagrange/engine/changes/record_invocation.ex`;
  no test file names `Lagrange.Engine.Account`.

## Decisions

### D1. The target interface

New public functions on `Lagrange.Engine.Roles.Model.Harness.Wire`, each
taking a `Wire.line()` (an `Event.t()` or a raw map):

```elixir
@type block :: String.t()
@type stream_step ::
        {:open, index :: integer() | nil, block(), tool :: String.t() | nil}
        | {:extend, index :: integer() | nil, :text | :thinking | :input_json | :other, binary() | nil}
        | {:close, index :: integer() | nil}

@spec stream_step(line()) :: stream_step() | nil
@spec assistant?(line()) :: boolean()
@spec message_id(line()) :: String.t() | nil
@spec tool_uses(line()) :: [{id :: String.t(), name :: String.t() | nil}]
@spec figures(line()) :: %{
        session_id: String.t() | nil,
        input_tokens: term(), output_tokens: term(),
        cache_read_tokens: term(), cache_write_tokens: term(),
        cost_usd: term(), turns: term(), duration_ms: term()
      }
@spec budget_capped?([line()]) :: boolean()
@spec cwd(line()) :: String.t() | nil
```

`figures/1` returns the result line's values as the harness wrote them;
`Account` keeps its `int/1` and `cost/1` conversions, so its output is
unchanged. `stream_step/1` answers `nil` for any line that is not a
stream block event; `{:extend, _, :other, nil}` stands for a delta whose
type the platform has no name for, which `Prose` and `ReplySummary`
ignore today.

### D2. Consumers match on answers, not keys

`Prose.boundary/5` matches `stream_step/1` and `tool_uses/1`;
`ReplySummary.feed/2` matches `stream_step/1`; `Account` uses
`assistant?/1`, `message_id/1`, `tool_uses/1` and `figures/1`;
`Roles.Model.at_ceiling?/1` calls `budget_capped?/1`;
`ToolCalls.remember_root/2` calls `cwd/1`. No consumer keeps a string
literal that names a vendor key.

### D3. Characterize first where no test reads the module

`Prose`, `Account` and the budget park have no direct test. Tasks 1.1 and
1.2 pin their outputs on recorded lines before any read moves, so the
move is proven by tests written against today's code.

## Reuse record

- `Wire.raw/1`, `Wire.result/1` and `Wire.session_id/1`: reused by the
  new functions.
- `Harness.block_deltas/1`: kept for the deltas `Prose` buffers; only the
  boundary reads move.
- Rejected: new `Harness` callbacks for the five reads. The port is the
  harness adapter's contract (37 callbacks); `Wire` is where the engine
  reads keys above it, by its own moduledoc.

## Risks / Trade-offs

- `Wire` grows by about seven public functions, and its `api.snapshot`
  lines with it. Accepted: they are the reads the moduledoc already
  promises are there.
- A changed match order in `Prose.boundary/5` could emit a transcript row
  at a different moment. Mitigation: task 1.1's test asserts the rows and
  their order, not only their text.
