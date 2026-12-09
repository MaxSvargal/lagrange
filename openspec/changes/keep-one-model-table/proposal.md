## Why

The figures for a model live in four places, and the token-economy changes are about to add a fifth:

- `packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex:40-82`: efforts and `usd_per_mtok` (input and output only) per model id, for tenant runs.
- `packages/lagrange_loop/lib/lagrange/loop/weights.ex:11`: token-class weights `1, 1.25, 0.1, 5`. They are fixed price shares from an older price list, and they have no one-hour write class.
- `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex:276-279`: the refusal classifier, a regex over `seven_day|weekly|7-day` that knows no model family.
- `packages/lagrange_loop/lib/lagrange/loop/config.ex:784-812`: the loop's model entries, checked for a model name but not against any list of models or efforts.
- Planned: `price-each-call-by-its-model` (`coding-loop/FR-2166`) adds a `prices:` default table in the loop, and `hold-only-the-model-a-weekly-limit-names` (`coding-loop/FR-2168`) parses `seven_day_<family>`.

The copies already disagree. The catalog prices Haiku 4.5 at 1/5, and `price-each-call-by-its-model` cites Haiku 5.5 at 0.10/0.50. The weights count a cache read as 0.1 of input, while the 2026-11-03 list cited there bills 0.05 for opus and sonnet. The weights also count a one-hour write as 1.25, while the list bills 2. On the 217 week to 2026-12-09, the weights put cache reads at 54% of weighted tokens, while one-hour writes were 44% of the money (`price-each-call-by-its-model`, design Evidence). A model release means editing every copy, and nothing says which copy is right.

`lagrange_loop` sits in the `library` layer and cannot depend on `lagrange_model_access` in `framework` (`ops/layers.exs:199-237`). So the one table goes into a new library-layer package that both depend on.

## What Changes

- **`model-access/FR-082`: one model table in `lagrange_models`.** A new library-layer package with no dependencies holds `Lagrange.Models`. Each row is one model id with its family (`opus`, `sonnet`, `haiku`, ...), the CLI aliases it answers to, its efforts, and its list prices per MTok for five token classes: input, output, cache read, five-minute write and one-hour write. A row may add a context step and fast-mode prices. Each family names its weekly-limit window. A lookup takes a full id, a provider id or an alias, and answers `:unknown` for anything else.
- **`model-access/FR-083`: the catalog reads the table.** `Lagrange.ModelAccess.Catalog` takes efforts, `usd_per_mtok` and `fast_usd_per_mtok` from the table and keeps providers, kind and `tools?`. Every price it charges a tenant stays as it is today, byte for byte.
- **`coding-loop/FR-2184`: the loop reads the table.**
  - The default weights of `coding-loop/FR-453` become the price shares of the table's reference family, opus, with one-hour writes as a fifth class.
  - The `session_spend` and `change_spend` defaults are rescaled so that the measured week's mix halts at the same point.
  - The refusal classifier names the family from the table's limit windows.
  - Config load refuses an entry whose effort the model's row does not accept, and warns on a model the table does not know.
- **Order.** `price-each-call-by-its-model` gains this change in `depends_on` and takes its default prices from the table, so `prices.ex` is never written. `hold-only-the-model-a-weekly-limit-names` lands first, because it cuts the hours the account is held. Task 3.2 points its family parsing at the table.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: `model-access/FR-082`, `model-access/FR-083` (added).
- `coding-loop`: `coding-loop/FR-2184` (added).

## Non-Goals

- Changing a tenant's price. The catalog keeps its input/output pricing and its estimate rule (`model-access/FR-070`, `FR-072`). Cache classes in tenant billing are their own change.
- Fetching prices from a provider at run time. The table is code, and a price change is a reviewed commit.
- Moving providers, harness kinds or `tools?` out of the catalog. Only the loop's tenant-free figures are shared.
- A per-product price override. `loop: [budget: [prices:]]` of `FR-2166` stays the override, and the table supplies its defaults.

## Metric

- `model_figure_copies`: places in `packages/` that hold a model's price, effort list, token-class weight or limit family. Baseline: 4 on 2026-12-09 (Why), 5 once `FR-2166` lands as planned. Target: 1, `packages/lagrange_models/lib/lagrange/models.ex`. Guards: every catalog price equal to today's, and the loop's p90 session halting within 2% of the same weighted point as before. Details in design.md, Observability.

## Consumers

- `lagrange_loop`: `packages/lagrange_loop/lib/lagrange/loop/weights.ex`
- `lagrange_model_access`: `packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex`

Cost: one package with one module (a table and five lookup functions), no options.
Escape hatch: a product sets `loop: [budget: [weights:, prices:]]` and `loop: [models:]` as today. The table supplies defaults and never overrides a setting.

## Impact

- New `packages/lagrange_models/` (`mix.exs`, `lib/lagrange/models.ex`, tests), added to `ops/layers.exs` `library`, the workspace's package list and `docs/agents/codemap.md`.
- `packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex`, `packages/lagrange_model_access/mix.exs`.
- `packages/lagrange_loop/lib/lagrange/loop/weights.ex`, `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, `packages/lagrange_loop/lib/lagrange/loop/config.ex`, `packages/lagrange_loop/mix.exs`.
- Approved changes edited: `price-each-call-by-its-model` (`depends_on`, and default prices read from the table).
- Products: none must change.
