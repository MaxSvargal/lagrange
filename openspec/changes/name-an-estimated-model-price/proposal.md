## Why

`hold-model-limits-for-an-unknown-region-or-price` prices a call to a model the catalog does not know at the catalog's highest prices when the deployment sets none (its D2), and reads a malformed `OPENAI_COMPATIBLE_USD_PER_MTOK` as unset (its D4). Both are deliberate and safe for budgets, and both are quiet:

- **A typo in the price reads as no price.** `Config.unpriced_usd_per_mtok/0` (`config.ex:35-50`) answers `nil` for `"0,5;1,5"`, so an operator who set a price sees calls cost the ceiling and nothing tells them their variable was ignored.
- **An estimate is visible only in a metering row's detail.** `Catalog.price/2` (`catalog.ex:123-134`) answers `{:estimated, _}`; `Api` marks the turn `cost_estimated` and `Consumption` writes it into `measurement_detail`. A budget that trips at the ceiling looks to the owner like real spend, and nobody is told which model to price.
- **`model-access/FR-070/S3` is tested beside the model role, not through it.** `unpriced_spend_test.exs` opens and settles the budget by hand (that change's D5), so a model role that stopped settling the estimate would still pass.
- **`mix lagrange.doctor`'s healthy run flakes.** `lagrange_doctor_test.exs:43` (`platform/FR-073/S2`, `assert :ok = Doctor.run([])`) failed intermittently in the 2026-11-05 lanes; no change owns it.

## What Changes

- **A malformed price is a boot warning.** A boot check names `OPENAI_COMPATIBLE_USD_PER_MTOK`, the value's shape it expected and that calls will be estimated, shown by `verify!/0` and `mix lagrange.doctor`.
- **The first estimate per model is told.** A warning names the model and the variable to set, once per model per node, and telemetry `[:lagrange, :model_access, :price, :estimated]` fires on every estimated call.
- **The budget scenario runs through the model role.**
- **The doctor flake is reproduced and its cause fixed.**

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `model-access`: `model-access/FR-071` (a malformed price is warned at boot), `model-access/FR-072` (an estimated price is told).

## Impact

- `lagrange_model_access`: `Config`, `Catalog.price/2` callers in `Api`, `Extension.boot_checks/0`, tests for `FR-070/S3` and `platform/FR-073/S2`.
- Operators: one more `:warn` line when the variable is malformed; one warning per unpriced model.

## Non-Goals

- Changing the ceiling estimate. It stays as `hold-model-limits` D2 chose; a person may revisit it (design Open Questions).
- Refusing to boot on a malformed price. A wrong price must not take the product down.

## Assumptions

- The boot check contract `:ok | {:warn, message} | {:error, message}` is unchanged.

## Consumers

- Axonn and Reelsberry deployments with an OpenAI-compatible endpoint.

Cost: one boot check, one warning with a per-node memory, one telemetry event, two test edits.
Escape hatch: setting the variable correctly silences both.
