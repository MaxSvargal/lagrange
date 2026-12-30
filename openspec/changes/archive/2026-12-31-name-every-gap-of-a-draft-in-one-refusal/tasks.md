## 1. The refusal (`verification/FR-12275`)

- [x] 1.1 Run the metric, contract, proposed contract and forward review checks together and join their findings (`verification/FR-12275/S1`). {tokens: 6000} {tier: standard}
  Verify: `packages/gatehouse_openspec/test/gatehouse/open_spec/approve_gaps_test.exs` green.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- only the first gap is kept
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_gaps_test.exs -- "one refusal names the metric, the proposed contract and the forward review"
- [x] 1.2 Write no derived contract into a draft without its metric (`verification/FR-12275/S2`). {tokens: 3000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/gatehouse_openspec/lib/gatehouse/open_spec/approve.ex -- the derived contract is written although the metric is missing
  Caught-by: packages/gatehouse_openspec/test/gatehouse/open_spec/approve_gaps_test.exs -- "a missing contract is named beside the metric, and nothing is written"
