## 1. Prices

- [ ] 1.1 Split unset from malformed in `Config` and add the `unpriced_price` boot check (D1); verify `model-access/FR-071/S1` and `S2` in `packages/lagrange_model_access/test/lagrange/model_access/unpriced_price_check_test.exs`; oracle: a check that answers `:warn` whenever `unpriced_usd_per_mtok/0` is `nil` fails S2.
- [ ] 1.2 Add `Catalog.told_estimate/1` and call it from `Api` (D2); verify `model-access/FR-072/S1` in `packages/lagrange_model_access/test/lagrange/model_access/estimated_price_test.exs`; oracle: logging on every call fails S1's one-warning assertion.

## 2. Tests that guard less than they claim

- [ ] 2.1 Drive `model-access/FR-070/S3` through `Roles.Model` (D3); verify the scenario passes; oracle: a model role that skips `Budget.settle/4` for an estimated turn fails it, where the current by-hand test passes.
- [ ] 2.2 Reproduce the `platform/FR-073/S2` flake (D4) with `--repeat-until-failure 200`, record the seed and output here, fix the cause; verify 200 repeats pass; oracle: the recorded seed fails before the fix.

## 3. Gates

- [ ] 3.1 Run `mix precommit`, `mix openspec.check` and `openspec validate name-an-estimated-model-price --strict`.
