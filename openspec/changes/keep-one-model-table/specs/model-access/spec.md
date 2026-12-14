## ADDED Requirements

### Requirement: `model-access/FR-082` - one table holds each model's family, efforts, prices and limit window

The library-layer package `lagrange_models`, with no runtime dependencies, SHALL hold `Lagrange.Models`. Its table SHALL have one row per model id, and each row SHALL give:
- `family`;
- `aliases`: the CLI aliases that resolve to it;
- `efforts`: the effort levels it accepts;
- `prices`: list prices in USD per million tokens for `input`, `output`, `cache_read`, `cache_write_5m` and `cache_write_1h`.

A row MAY add `above: N` with the prices beyond N context tokens, and `fast` prices. An alias SHALL resolve to exactly one row. Each family SHALL name its weekly-limit window as the rate-limit type that names it, such as `seven_day_opus`. The table SHALL name one reference family for token-class shares. `Lagrange.Models` SHALL answer the following, and SHALL answer `:unknown` for an id, alias or type it does not hold:
- `row/1`, by full id, provider id or alias;
- `family/1`, by the same keys;
- `prices/2`, a row's prices at a context size;
- `shares/0`, the reference family's prices as shares of its input price;
- `limit_family/1`, by rate-limit type.

Adding or repricing a model SHALL be a change to the table alone.

#### Scenario: an alias and a full id find the same row {#model-access/FR-082/S1}
- **GIVEN** the shipped table
- **WHEN** `row("opus")` and `row("claude-opus-5-5")` are read
- **THEN** both return the same row, with family `opus` and all five price classes set

#### Scenario: the context step applies above its bound {#model-access/FR-082/S2}
- **GIVEN** a row with `input: 0.10` and `above: 100_000` with `input: 0.50`
- **WHEN** `prices(row, 150_000)` and `prices(row, 50_000)` are read
- **THEN** the first gives input 0.50 and the second 0.10

#### Scenario: an unknown model is unknown, not an error {#model-access/FR-082/S3}
- **GIVEN** the shipped table
- **WHEN** `row("claude-opus-9")` and `limit_family("seven_day_mythic")` are read
- **THEN** both return `:unknown`

#### Scenario: one alias, one row {#model-access/FR-082/S4}
- **GIVEN** the shipped table
- **WHEN** a test collects every alias across rows
- **THEN** no alias appears in two rows

### Requirement: `model-access/FR-083` - the catalog takes efforts and prices from the table

`Lagrange.ModelAccess.Catalog` SHALL read each Claude model's `efforts`, `usd_per_mtok` (`input` and `output`) and `fast_usd_per_mtok` from `Lagrange.Models`, and SHALL keep `providers`, `kind` and `tools?` itself. A catalog model with no row in the table SHALL be unpriced, as `model-access/FR-070` treats it. Every price `Catalog.price/3` returns SHALL equal the price it returned before this requirement, for every catalog model, usage and mode.

#### Scenario: catalog prices are unchanged {#model-access/FR-083/S1}
- **GIVEN** the recorded results of `Catalog.price/3`, taken before the move, for every catalog model with 1000 input and 500 output tokens, fast and not
- **WHEN** `Catalog.price/3` runs after the move
- **THEN** every result equals its recording

#### Scenario: a repriced row reaches the catalog {#model-access/FR-083/S2}
- **GIVEN** a test table where `claude-sonnet-5-5` has `input: 3`
- **WHEN** the catalog prices 1_000_000 input tokens on it
- **THEN** the price is 3 USD
