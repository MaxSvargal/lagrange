## Context

On `main` (ebcf892d): `Config.unpriced_usd_per_mtok/0` answers `nil` for unset and malformed alike. `Catalog.price/2` answers `{:ok | :estimated, price}`. `Api.estimated/2` sets `"cost_estimated"` on the turn; `Consumption.price_detail/1` writes it to the metering row. `Extension.boot_checks/0` lists `credential_key` and `region_map`.

## Decisions

### D1. Unset and malformed part in Config

`Config.unpriced_price/0` answers `:unset`, `{:ok, rates}` or `{:malformed, value}`; `unpriced_usd_per_mtok/0` keeps its answer for the pricer. A new boot check `unpriced_price` answers `{:warn, message}` for `{:malformed, _}`, naming the variable and the expected `"<input>,<output>"` shape, and never prints the value beyond its first 40 characters. Alternative: an `:error`. Rejected: the pricer already falls back to the ceiling, which is safe; a boot refusal over a price would stop a product for a cosmetic fault.

### D2. Told once per model per node

`Api` calls `Catalog.told_estimate/1` when a turn is estimated. It emits telemetry every time and logs a warning the first time a model is seen, remembered in `:persistent_term` under the model's name. A restart warns again; that is the intended reminder. Alternative: a warning per call. Rejected: a busy flow would flood the log.

### D3. FR-070/S3 through the model role

The test drives `Lagrange.Engine.Roles.Model` against the `:api` adapter's test endpoint inside `lagrange_model_access`, where `hold-model-limits` D5 placed it, and asserts the budget's settled spend. The by-hand `open_call`/`settle` calls go.

### D4. The doctor flake

Reproduce with `mix test test/mix/tasks/lagrange_doctor_test.exs:43 --repeat-until-failure 200`, record the failing output and the seed in the task, find the cause (a likely candidate: an `async` test changing `:lagrange_kernel` config the doctor reads), and fix it there. If the cause is shared config, the fix is the test kit's config isolation, not a retry.

## Enforcement

Tests per scenario; D4 by 200 repeats without a failure after the fix.

## Reuse record (Principle XI)

| Candidate | Verdict |
|---|---|
| `Extension.boot_checks/0` and its `:warn` outcome | Reused for D1, as `hold-model-limits` D3 did for regions. |
| `Config.unpriced_usd_per_mtok/0` | Reused; its parsing moves into `unpriced_price/0`. |
| `Api.estimated/2` | Reused as the call site for D2. |
| `:telemetry.execute/3` | Reused. |

## Risks / Trade-offs

- [`:persistent_term` writes are global] → One write per unpriced model per node lifetime; a catalog of models is small.

## Migration Plan

Additive. Rollback is a revert.

## Open Questions

- Whether an unknown model should be priced at the ceiling at all (`hold-model-limits` D2) is a person's call; this change only makes the estimate visible.
