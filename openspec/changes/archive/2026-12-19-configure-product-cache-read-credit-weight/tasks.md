## 1. Platform credit calculation

- [x] 1.1 Implement product-scoped cache-read weighting in the shared credit calculation and all token-to-credit aggregates identified by the proposal. Reuse the product configuration and metering interfaces. Keep exact precision through summation and apply it at the existing rounding boundary. Verify: `metering/FR-043/S1` and `metering/FR-043/S2` in `packages/lagrange_billing/test/contract/cache_read_credit_weight_test.exs` pass, and period totals, incremental standing and project usage agree with a full recount. {tokens: 35000}
  Fault-injection plan: Temporarily apply the default weight to the opted-in period aggregate. The case for `metering/FR-043/S1` must fail.
  Oracle: 17,152,854 cache-read tokens and 922,928 ordinary agent tokens at 50,000 tokens per credit give 52.764268 credits at one tenth and 361.51564 at full weight.
  Fault-injection: packages/lagrange_kernel/lib/lagrange/metering/actions/period_totals.ex:98 -- weight Decimal.new(1) instead of the product's in the period aggregate
  Caught-by: packages/lagrange_billing/test/contract/cache_read_credit_weight_test.exs:117 -- "cache reads count at the product's rate" (metering/FR-043/S1) fails

- [x] 1.2 Verify: `metering/FR-043/S3` in `packages/lagrange_billing/test/contract/cache_read_credit_weight_test.exs` proves subscription allowance and applicable overage consume the same weighted usage as standing, including the limit boundary. Cover tenant-funded tokens, cache writes, image usage and settled charges. Provide the exact reviewed revision and the existing interface Axonn should call for its analytics. {after: 1.1} {tokens: 23000}
  Fault-injection plan: Temporarily bypass the weighting for the applicable overage-path aggregation. The test comparing it with the weighted period usage must fail.
  Oracle: The incident aggregate stays below 125 credits with the opted-in policy. The default and unaffected usage match the existing calculation.
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:615 -- add back nine tenths of the platform-funded cache reads to the renewal's overage tokens
  Caught-by: packages/lagrange_billing/test/contract/cache_read_credit_weight_test.exs:190 -- "the renewal's overage counts the standing's weighted usage" (metering/FR-043/S3) fails
