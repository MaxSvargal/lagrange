## Why

Owner, 2026-12-09 (translated): "Are our prices computed correctly with respect to cache hits at 10% of the total cost, and the rest?"

They are not, for three reasons, read on 2026-12-09:

1. **Cache reads are weighed at 0.1 of input; Opus 5.5 and Sonnet 5.5 bill them at 0.05.** `Lagrange.Loop.Weights` (`coding-loop/FR-453`, `packages/lagrange_loop/lib/lagrange/loop/weights.ex:11`) uses `input: 1.0, cache_creation: 1.25, cache_read: 0.1, output: 5.0`. The published price list (claude-api reference, 2026-11-03) gives cache reads at $0.20 per MTok on Opus 5.5 ($4 input) and $0.10 on Sonnet 5.5 ($2 input). A coder session reads about 96% of its context from cache, so reads are the biggest class and are counted double.
2. **One-hour cache writes are weighed as five-minute ones.** `Stream.figures/2` already splits `cache_write_5m` and `cache_write_1h`, but the weights know one `cache_creation` class at 1.25. A one-hour write bills at 2.0, and `give-loop-coders-a-haiku-scout-and-a-stable-prefix` (`coding-loop/FR-2162`) moves coder sessions to the one-hour TTL.
3. **Weighted tokens ignore the model.** One opus input token costs two sonnet tokens and forty haiku tokens (haiku 5.5 $0.10 per MTok up to 100K context, $0.50 above). `route-each-task-by-its-tier` compares tiers by weighted tokens per closed task (`coding-loop/FR-2159`), which would show a haiku task and an opus task of equal volume as equal cost.

`cost_usd` comes from the CLI's `total_cost_usd` (`packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:139`), which nothing checks; on a Team seat it is a list-price estimate, not a bill.

## What Changes

- **`coding-loop/FR-2166`: each call gets a cost from its model's price.** `loop: [budget: [prices:]]` maps a model family (`opus`, `sonnet`, `haiku`, matched in the call's model id) to per-MTok prices for input, output, cache read, five-minute write and one-hour write, with an optional context step (`above: N` and the prices beyond it). Defaults are the published 2026-11-03 list: opus `4 / 20`, sonnet `2 / 10`, cache read `0.05×` input, writes `1.25×` (5m) and `2×` (1h); haiku `0.10 / 0.50`, `0.50 / 2.50` above 100K, cache read `0.1×` input. A call on a model no key matches adds to `cost_unpriced_tokens`, not to `cost`; subagent calls are priced by their own model. Each `turn` event carries `cost`, the sum of its calls. `metrics --tokens` and the per-tier lines of `FR-2159` add cost per closed task beside weighted tokens.
- **`coding-loop/FR-2167`: computed cost is checked against the CLI's.** When a turn's `cost` and `total_cost_usd` differ by more than 5% of the larger, the turn event records `cost_gap` with both figures and `metrics --tokens` lists the gaps of the week. A gap is a warning; it never stops a turn.

Weighted tokens (`coding-loop/FR-453`) stay as they are: they bound sessions and changes in tokens, and their caps were tuned on today's weights. Price is a new figure beside them, not a new meaning for them.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `coding-loop`: `coding-loop/FR-2166`, `coding-loop/FR-2167` (added).

## Non-Goals

- Changing the weights of `FR-453` or the caps they feed. Moving cache reads to 0.05 would loosen every session and change cap by about a third; that is a tuning decision for after a week of cost figures.
- A billing record. On Team seats the account pays a seat price; `cost` is the list-price equivalent used to compare tiers and models.
- Fetching prices at run time. The table is a setting, updated with the platform or by a product.

## Metric

- `cost_usd_per_closed_task`. Baseline: no figure gives the loop's spend by model; the week to 2026-12-09 on 217 comes to about $767 at opus list price, 44% of it one-hour cache writes. Target: every `turn` event carries `cost`, and cost per closed task falls by at least 40% once tier routing and briefs land. Guards: under 5% of turns with `cost_gap`, `cost_unpriced_tokens` under 1% of tokens, first-pass share per tier within 10 points. Details in design.md, Observability.

## Impact

- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex` (the call's model and TTL split per call, `cost`), new `packages/lagrange_loop/lib/lagrange/loop/prices.ex`, `packages/lagrange_loop/lib/lagrange/loop/config.ex` (`budget: [prices:]`), `packages/lagrange_loop/lib/lagrange/loop/tokens.ex` (cost columns, gap list), `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and `packages/lagrange_loop/lib/lagrange/loop/reviewer.ex` (the `turn` event).
- Products: none must change; `.gatehouse.exs` may override any price.
