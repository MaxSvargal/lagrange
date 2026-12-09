## Context

`Lagrange.Loop.Agent.Stream.call/1` gives each model call's input, cache-creation, cache-read and output tokens (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:64-78`); `figures/2` sums them, splits the cache writes by TTL over the turn and takes `cost_usd` from the CLI result (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:107-139`). `Lagrange.Loop.Weights` weighs four classes (`packages/lagrange_loop/lib/lagrange/loop/weights.ex:10-11`). The `turn` event is written by the runner (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1804`) and the reviewer (`packages/lagrange_loop/lib/lagrange/loop/reviewer.ex:134-157`).

## Evidence

- Published prices, claude-api reference cached 2026-11-03: Opus 5.5 $4 input, $20 output; Sonnet 5.5 $2, $10; cache read $0.20 and $0.10 (0.05×); cache writes 1.25× (5 minutes) and 2× (1 hour); Haiku 5.5 $0.10 and $0.50 up to 100K context, $0.50 and $2.50 above. The list states no Haiku 5.5 cache-read price; the default takes 0.1× input until a bill shows otherwise.
- Coder sessions on 217 (2026-12-08): about 96% of input tokens are cache reads; the first call writes about 14.5K tokens.
- Example, one sonnet call of 1000 input, 2000 one-hour write, 10000 cache read, 500 output: $0.016 at list price; today's weights give 7000 weighted tokens for it and the same 7000 for the same call on opus, which costs $0.032.

## Goals / Non-Goals

Goals: a list-price cost per call and turn that tells models apart; a check that the table matches what the CLI computes. Non-goals: proposal.md.

## Decisions

- **Price per call, not per turn.** A turn's calls may run on different models (the scout of `FR-2160` runs on haiku inside a sonnet or opus turn), and the haiku step depends on each call's context.
- **Family match, not exact ids.** `claude-opus-5-5` and `claude-opus-5` both match `opus`; a product sets an exact id key when two versions of a family differ in price. The longest matching key wins.
- **Keep weighted tokens.** Caps on sessions (`FR-285`) and changes (`FR-282`) are tuned in weighted tokens; changing their meaning would move every cap at once. Cost is a separate figure first.
- **5% gap threshold.** The CLI rounds and may price a model the table does not know; 5% separates rounding from a wrong table entry.

## Risks / Trade-offs

- [Prices change with a model release] -> the defaults ship with the platform; the gap check of `FR-2167` shows a stale entry within a day.
- [A call reports no model] -> it is priced by the turn's entry model and counted in `cost_unpriced` so the gap is visible.
- [Haiku cache-read price assumed] -> named in Evidence; the gap check and a bill correct it.

## Forward review

### Related changes

- `weigh-the-session-spend-by-token-price`: depends; it owns `FR-453` and the weights this change leaves alone.
- `route-each-task-by-its-tier`: `FR-2159` per-tier lines gain cost per closed task.
- `give-loop-coders-a-haiku-scout-and-a-stable-prefix`: its one-hour TTL makes the 2× write price matter; its scout calls are priced as haiku.
- `measure-token-use-cache-reuse-and-limit-windows`: its report gains the cost columns.

### Options

Two-way door: the table is a setting; removing `cost` from the report leaves weighted tokens as today.

### Load and time budget

One map lookup per call; no new reads.

### Complexity

O(calls) per turn.

### Resource bounds

One float per call and per turn event.

### Recursion and re-entry

Pricing is a pure function of the call and the table.

### Failure and degraded mode

No model on a call: priced by the entry model, counted unpriced. No CLI cost: no gap check for that turn.

### Security and tenancy

No new data leaves the host; prices are public.

### Public interface

`loop: [budget: [prices:]]`; `cost`, `cost_gap` and `cost_unpriced` in `turn` events; cost columns in `metrics --tokens`. Additive.

### Observability

`metrics --tokens` shows cost per closed task per tier and the week's gaps.

### Second and third step

After a week of cost figures: decide whether the session and change caps move from weighted tokens to cost, and retune `FR-453` weights to the 5.5 price shares.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/weights.ex:10-11`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:64-78`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:107-139`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:901-903`.
