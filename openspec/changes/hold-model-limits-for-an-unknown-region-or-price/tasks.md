## 1. Regions

- [x] 1.1 Turn the boot test of `model-access/FR-063/S2` around first, so that `AWS_REGION=ap-northeast-1` with no residency must boot with one warning. It is red on `main`. Then answer `{:ok, :unknown}` for an unmapped region, make `check_regions/1` warn, and list the region in `mix lagrange.doctor`. Verify `model-access/FR-063/S1`, `S2` and `S3`. Oracle: making `check_regions/1` return `:ok` without giving the binding a jurisdiction passes S2, but S3 then resolves to the unmapped binding, because `nil` slips past a residency filter that checks membership in a list of denied places.
  Fault-injection: the residency filter in `Lagrange.Engine.Profiles.Residency` keeps a candidate whose jurisdiction is not in a list of denied places.
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/resident_binding_test.exs:92` (resolves to `:bedrock`).
  Fault-injection: `check_regions/1` answers `:ok` for an unmapped region.
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/boot_check_test.exs:154` and `binding_jurisdiction_test.exs:48` (no warning names the region).
- [x] 1.2 Keep the boot stop for a misspelled `OPENAI_COMPATIBLE_JURISDICTION`, with a test naming the value. Oracle: treating it like an unmapped region boots a deployment that named a place on purpose and got it wrong.
  Fault-injection: an adapter jurisdiction outside the known ones answers `{:ok, :unknown}`, as an unmapped region does.
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/binding_jurisdiction_test.exs:62` (the boot check warns and `verify!/0` boots).

## 2. Price

- [x] 2.1 Write the pricing test first. S1 and S2 are red on `main` (`cost_usd` is `nil`). Then read `OPENAI_COMPATIBLE_USD_PER_MTOK` in the package's Config module, fall back to the catalog's highest prices in `Catalog.price/2`, and mark the turn `cost_estimated`. Verify `model-access/FR-070/S1` and `S2`. Oracle: falling back to the cheapest or the average price passes a test that only checks for a non-nil price, so S2 asserts the exact highest-price sum.
  Fault-injection: the fallback takes the catalog's cheapest prices (`Enum.min` for `Enum.max`).
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/unpriced_model_test.exs:85` (`cost_usd` is 6.0, not 24.0).
  Fault-injection: the estimated turn is not marked `cost_estimated`.
  Caught-by: `packages/lagrange_model_access/test/lagrange/model_access/unpriced_model_test.exs:85` (`cost_estimated` is `nil`).
- [x] 2.2 Write the run-bound test first, red on `main` (the second call is made). Then check that the estimate reaches the run's spending bound through `total_cost_usd`. Verify `model-access/FR-070/S3`. Oracle: adding the estimate to the emitted turn but not to `state.cost` passes S2 and fails S3.
  Fault-injection: the `:api` loop emits the estimate on the turn but leaves `state.cost` unchanged.
  Caught-by: `packages/lagrange_model_access/test/lagrange/engine/flow/unpriced_spend_test.exs:129` (the second call is made).

## 3. Gates

- [ ] 3.1 Run `mix precommit` and `openspec validate hold-model-limits-for-an-unknown-region-or-price --strict`.
