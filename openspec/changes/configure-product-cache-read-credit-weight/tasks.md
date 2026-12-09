## 1. Platform credit calculation

- [ ] 1.1 Implement product-scoped cache-read weighting in the shared credit calculation and all token-to-credit aggregates identified by the proposal. Reuse the product configuration and metering interfaces. Keep exact precision through summation and apply it at the existing rounding boundary. Verify period totals, incremental period standing, and project usage agree with a full recount, with and without the policy. {tokens: 35000}
  Fault-injection plan: Temporarily apply the default weight to the opted-in period aggregate. The case for `metering/FR-002/S3` must fail.
  Oracle: 17,152,854 cache-read tokens and 922,928 ordinary agent tokens at 50,000 tokens per credit give 52.764268 credits at one tenth and 361.51564 at full weight.

- [ ] 1.2 Verify subscription allowance and applicable overage consume the same weighted usage as standing, including the limit boundary. Cover tenant-funded tokens, cache writes, image usage and settled charges. Provide the exact reviewed revision and the existing interface Axonn should call for its analytics. {after: 1.1} {tokens: 23000}
  Fault-injection plan: Temporarily bypass the weighting for the applicable overage-path aggregation. The test comparing it with the weighted period usage must fail.
  Oracle: The incident aggregate stays below 125 credits with the opted-in policy. The default and unaffected usage match the existing calculation.
