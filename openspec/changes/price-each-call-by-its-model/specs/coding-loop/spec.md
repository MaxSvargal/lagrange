## ADDED Requirements

### Requirement: `coding-loop/FR-2166` - each model call is priced by its model

`loop: [budget: [prices:]]` SHALL map a model key to per-million-token prices for `input`, `output`, `cache_read`, `cache_write_5m` and `cache_write_1h`, with an optional `above: N` and a second price set of the same names that applies to every token of a call whose context (its input, cache-write and cache-read tokens) exceeds `N`. A call SHALL be priced by the longest key that is a substring of its model id. The platform defaults SHALL be `opus` input 4, output 20, cache read 0.20, writes 5.00 and 8.00; `sonnet` input 2, output 10, cache read 0.10, writes 2.50 and 4.00; `haiku` input 0.10, output 0.50, cache read 0.01, writes 0.125 and 0.20, and above 100000 input 0.50, output 2.50, cache read 0.05, writes 0.625 and 1.00. A product SHALL be able to replace or add any key. Config load SHALL refuse a negative price, an unknown price name, a missing price name, or an `above:` that is not a positive integer.

Each `turn` event SHALL carry `cost`, the sum of its calls' prices in USD, calls of a subagent included, each call priced by its own model. A call that reports no model SHALL be priced by the turn's entry model. A call on the model `<synthetic>` SHALL cost 0. A call whose model matches no key SHALL add nothing to `cost` and its tokens to `cost_unpriced_tokens`. A call's cache writes with no TTL split SHALL be priced at the one-hour rate. When the result reports `usage.output_tokens` above the sum of the calls' output, the difference SHALL be priced at the output price of the turn's entry model. `mix lagrange.loop metrics --tokens` SHALL show cost per closed task beside weighted tokens, per tier where `coding-loop/FR-2159` gives tier lines.

#### Scenario: one sonnet call priced {#coding-loop/FR-2166/S1}
- **GIVEN** a turn with one call on `claude-sonnet-5-5` of 1000 input, 2000 one-hour cache-write, 10000 cache-read and 500 output tokens, and the default prices
- **WHEN** its `turn` event is written
- **THEN** its `cost` is 0.016, and the same call on `claude-opus-5-5` gives 0.032

#### Scenario: the haiku context step {#coding-loop/FR-2166/S2}
- **GIVEN** two calls on `claude-haiku-5-5` with no cache, one of 50000 input and 1000 output tokens and one of 110000 input and 1000 output tokens
- **WHEN** they are priced with the defaults
- **THEN** the first costs 0.0055 and the second 0.0575

#### Scenario: a scout call inside a turn {#coding-loop/FR-2166/S3}
- **GIVEN** a sonnet turn whose stream holds one sonnet call, one haiku call and one call that reports no model
- **WHEN** its `turn` event is written
- **THEN** `cost` is the sonnet call priced as sonnet, plus the haiku call priced as haiku, plus the third call priced as sonnet

#### Scenario: an unknown model is counted, not guessed {#coding-loop/FR-2166/S4}
- **GIVEN** a turn whose stream holds one sonnet call, one call on `claude-fable-5-2` of 3000 input tokens, and one `<synthetic>` call, and no `fable` price key
- **WHEN** its `turn` event is written
- **THEN** `cost` is the sonnet call's price alone and `cost_unpriced_tokens` is 3000

### Requirement: `coding-loop/FR-2167` - computed cost is checked against the agent CLI's

When a turn's result reports `total_cost_usd`, its `cost_unpriced_tokens` is 0, and `total_cost_usd` differs from the turn's `cost` by more than 5% of the larger of the two, the `turn` event SHALL carry `cost_gap` with both figures, and `mix lagrange.loop metrics --tokens` SHALL list the week's turns with a gap and their share of all turns. A turn of several agent CLI invocations SHALL compare the sum of their `total_cost_usd` with its `cost`. A gap SHALL NOT stop, retry or hold a turn.

#### Scenario: a gap is recorded {#coding-loop/FR-2167/S1}
- **GIVEN** a turn whose computed `cost` is 0.016 and whose result reports `total_cost_usd` 0.020
- **WHEN** its `turn` event is written
- **THEN** it carries `cost_gap` with 0.016 and 0.020, and the turn's outcome is unchanged

#### Scenario: rounding is not a gap {#coding-loop/FR-2167/S2}
- **GIVEN** a computed `cost` of 0.0160 and `total_cost_usd` of 0.0162
- **WHEN** its `turn` event is written
- **THEN** it carries no `cost_gap`
