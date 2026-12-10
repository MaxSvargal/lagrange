## Context

`Lagrange.Loop.Agent.Stream.call/1` gives each model call's input, cache-creation, cache-read and output tokens (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:64-78`); `figures/2` sums them, splits the cache writes by TTL over the turn and takes `cost_usd` from the CLI result (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:107-139`). `Lagrange.Loop.Weights` weighs four classes (`packages/lagrange_loop/lib/lagrange/loop/weights.ex:10-11`). The `turn` event is written by the runner (`packages/lagrange_loop/lib/lagrange/loop/runner.ex:1804`) and the reviewer (`packages/lagrange_loop/lib/lagrange/loop/turn/review.ex:175-205`).

## Evidence

- Published prices, claude-api reference cached 2026-11-03: Opus 5.5 $4 input, $20 output; Sonnet 5.5 $2, $10; cache read $0.20 and $0.10 (0.05×); cache writes 1.25× (5 minutes) and 2× (1 hour); Haiku 5.5 $0.10 and $0.50 up to 100K context, $0.50 and $2.50 above. Haiku 5.5 cache reads bill at 0.1× input, not 0.05× (prompt-caching reference of the same source); its tokenizer gives about 30% more tokens for the same text than Opus 5.5 and Sonnet 5.5.
- Coder sessions on 217 (2026-12-08): about 96% of input tokens are cache reads; the first call writes about 14.5K tokens.
- Transcripts on 217, seven days to 2026-12-09, 671 sessions and 17013 main-chain calls, 98% on opus: 1,193,910,264 cache-read, 42,481,938 cache-write (all one-hour, none five-minute), 33,566 input and 9,400,553 output tokens. At opus list price that is about $767 a week: one-hour writes $340 (44%), reads $239 (31%), output $188 (25%), input under $1. Today's weights put reads at 119M of 220M weighted tokens (54%) and writes at 53M (24%): reads look like the biggest cost, writes are.
- `Stream.call/1` already folds the CLI's one-event-per-content-block stream into one call by message id and input figures (`coding-loop/FR-376`), and `figures/2` takes the turn's output from the result when it reports one (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:113-117`): per-call output in the stream can fall short of the result's.
- Example, one sonnet call of 1000 input, 2000 one-hour write, 10000 cache read, 500 output: $0.016 at list price; today's weights give 7000 weighted tokens for it and the same 7000 for the same call on opus, which costs $0.032.

## Goals / Non-Goals

Goals: a list-price cost per call and turn that tells models apart; a check that the table matches what the CLI computes. Non-goals: proposal.md.

## Decisions

- **Price per call, not per turn.** A turn's calls may run on different models (the scout of `FR-2160` runs on haiku inside a sonnet or opus turn), and the haiku step depends on each call's context.
- **Family match, not exact ids.** `claude-opus-5-5` and `claude-opus-5` both match `opus`; a product sets an exact id key when two versions of a family differ in price. The longest matching key wins.
- **Keep weighted tokens.** Caps on sessions (`FR-285`) and changes (`FR-282`) are tuned in weighted tokens; changing their meaning would move every cap at once. Cost is a separate figure first.
- **5% gap threshold.** The CLI rounds and may price a model the table does not know; 5% separates rounding from a wrong table entry. A turn with unpriced calls is not compared: the gap would only restate `cost_unpriced_tokens`.
- **Unknown models are counted, not guessed.** Pricing a `fable` call as the turn's opus entry would hide a wrong table behind a plausible number; `cost_unpriced_tokens` makes it visible and the fix is one key.
- **Cost is the figure that compares models.** Weighted tokens count tokens, and Haiku 5.5's tokenizer gives about 30% more of them for the same text; per-tier comparisons across models read `cost`, and weighted tokens stay for caps within one model.
- **Output the stream misses is priced at the entry model.** The result's output total is the reliable one; a shortfall against the calls' sum is priced at the main model, which writes almost all output.
- **Writes without a TTL split cost the one-hour rate.** Every write seen on 217 was one-hour; the upper bound errs toward a higher figure, never a hidden one.

## Risks / Trade-offs

- [Prices change with a model release] -> the defaults ship with the platform; the gap check of `FR-2167` shows a stale entry within a day.
- [A call reports no model] -> it is priced by the turn's entry model, the likeliest model of a call in that turn; a wrong guess shows as `cost_gap` against `total_cost_usd`.
- [Subagent calls are missing from the parent's stream] -> the scout probe of `give-loop-coders-a-haiku-scout-and-a-stable-prefix` settles whether they appear; if they do not, `cost` falls short and the gap check against `total_cost_usd` shows it on every scout turn.
- [`total_cost_usd` is the CLI's own list-price estimate] -> it is the only independent figure on a Team seat; a gap means one of the two tables is stale, and either is fixed by a setting.

## Forward review

### Related changes

- `keep-one-model-table`: depended on. `Prices.defaults/0` reads `Lagrange.Models` and holds no figures of its own.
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

`loop: [budget: [prices:]]`; `cost`, `cost_gap` and `cost_unpriced_tokens` in `turn` events; cost columns in `metrics --tokens`. Additive.

### Observability

`metrics --tokens` shows cost per closed task per tier, the week's gaps and `cost_unpriced_tokens`.

Metric `cost_usd_per_closed_task`, from `turn` events:
- Baseline: about $767 a week at list price for the Lagrange loop on 217 (Evidence), almost all opus; the per-closed-task figure is taken from the first full week after landing.
- Target: every `turn` event carries `cost`; after `route-each-task-by-its-tier` and `brief-thin-tasks-for-sonnet` land, cost per closed task falls by at least 40% against that first week.
- Guards: fewer than 5% of a week's turns carry `cost_gap`; `cost_unpriced_tokens` stays under 1% of a week's tokens; the first-pass share per tier of `coding-loop/FR-2159` does not fall by more than 10 points while cost falls.

### Second and third step

After a week of cost figures: decide whether the session and change caps move from weighted tokens to cost, and retune `FR-453` weights to the 5.5 price shares.

### Grounding

`packages/lagrange_loop/lib/lagrange/loop/weights.ex:10-11`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:64-78`,
`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:107-139`,
`packages/lagrange_loop/lib/lagrange/loop/config.ex:901-903`.
