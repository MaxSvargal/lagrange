## 1. The package and its table (`model-access/FR-082`)

- [ ] 1.1 {tier: standard} {tokens: 35000} Write `model-access/FR-082/S1` to `S4` first in `packages/lagrange_models/test/lagrange/models_test.exs`. Then create `packages/lagrange_models/` (`mix.exs` with no runtime deps, `lib/lagrange/models.ex` with the rows of design.md, Evidence, and `row/1`, `family/1`, `prices/2`, `shares/0` and `limit_family/1`). Add it to the `library` layer in `ops/layers.exs`, to the workspace package list and to `docs/agents/codemap.md`.
  Fault-injection: packages/lagrange_models/lib/lagrange/models.ex -- `prices/2` applies the step at or below `above`.
  Caught-by: packages/lagrange_models/test/lagrange/models_test.exs -- `model-access/FR-082/S2` (50_000 gives 0.50).
  Fault-injection: packages/lagrange_models/lib/lagrange/models.ex -- `row/1` raises on an unknown id.
  Caught-by: packages/lagrange_models/test/lagrange/models_test.exs -- `model-access/FR-082/S3` (raises, not `:unknown`).
  Verify: `cd packages/lagrange_models && MIX_DEPS_PATH="$PWD/../../deps" mix test` green.

## 2. The catalog reads it (`model-access/FR-083`)

- [ ] 2.1 {tier: deep} {tokens: 35000} Before moving anything, record `Catalog.price/3` for every catalog model as `model-access/FR-083/S1`'s fixture in `packages/lagrange_model_access/test/lagrange/model_access/catalog_table_test.exs`, and write `S2`. Then add `lagrange_models` to `packages/lagrange_model_access/mix.exs`, and read `efforts`, `usd_per_mtok` and `fast_usd_per_mtok` from `Lagrange.Models` in `packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex`.
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex -- `usd_per_mtok.input` read from the row's `cache_read`.
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/catalog_table_test.exs -- `model-access/FR-083/S1` (prices differ from the recording).
  Fault-injection: packages/lagrange_model_access/lib/lagrange/model_access/catalog.ex -- the catalog's own `usd_per_mtok` kept and the table ignored.
  Caught-by: packages/lagrange_model_access/test/lagrange/model_access/catalog_table_test.exs -- `model-access/FR-083/S2` (price stays 2 USD).
  Verify: `cd packages/lagrange_model_access && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/model_access/catalog_table_test.exs test/lagrange/model_access/catalog_test.exs` green.

## 3. The loop reads it (`coding-loop/FR-2184`)

- [ ] 3.1 {tier: standard} {tokens: 35000} Write `coding-loop/FR-2184/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/weights_table_test.exs`, S2 from the class totals of design.md, Evidence. Then add `lagrange_models` to `packages/lagrange_loop/mix.exs`, and derive `Weights.defaults/0` from `Lagrange.Models.shares/0` with the `cache_creation_1h` class in `packages/lagrange_loop/lib/lagrange/loop/weights.ex`. Feed one-hour writes from the stream's TTL split, and set `session_spend: 15.7` and `change_spend: 62.9` in `packages/lagrange_loop/lib/lagrange/loop/config.ex`, accepting a float there.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/weights.ex -- one-hour writes weighed at the five-minute share.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/weights_table_test.exs -- `coding-loop/FR-2184/S1` (`cache_creation_1h` is 1.25).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- `session_spend` left at 18.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/weights_table_test.exs -- `coding-loop/FR-2184/S2` (multiples differ by 13%).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/weights_table_test.exs test/lagrange/loop/stream_cost_test.exs` green.
- [ ] 3.2 {tier: standard} {tokens: 25000} Write `coding-loop/FR-2184/S3` first in `packages/lagrange_loop/test/lagrange/loop/limit_family_test.exs`. Then classify refusals through `Lagrange.Models.limit_family/1` in `packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex`, and point the `seven_day_<family>` parsing of `coding-loop/FR-2168` at it, keeping the text fallback as it is.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- `seven_day` alone mapped to the first family of the table.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/limit_family_test.exs -- `coding-loop/FR-2184/S3` (`seven_day` gives family `opus`).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/limit_family_test.exs` green.
- [ ] 3.3 {tier: standard} {tokens: 20000} Write `coding-loop/FR-2184/S4` first in `packages/lagrange_loop/test/lagrange/loop/entry_effort_test.exs`. Then check each entry's effort against its row in `entry!/2` of `packages/lagrange_loop/lib/lagrange/loop/config.ex`, and log a warning for an unknown model.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/config.ex -- an unknown model refused.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/entry_effort_test.exs -- `coding-loop/FR-2184/S4` (`claude-opus-9` raises).
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/entry_effort_test.exs test/lagrange/loop/standing_config_test.exs` green.
- [ ] 3.4 {no-behavior: docs text} {tier: mechanical} {tokens: 6000} Document `lagrange_models`, where to add a model, and the new weight class in `packages/lagrange_models/README.md` and `packages/lagrange_loop/usage-rules/`.

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} {tier: gate} Run the gates.
  Verify: `mix format --check-formatted`, `openspec validate keep-one-model-table --strict`, `mix gatehouse.openspec.ids`, `mix openspec.check`, `mix precommit` green.
