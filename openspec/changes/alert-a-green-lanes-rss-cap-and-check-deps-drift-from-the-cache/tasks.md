## 1. RSS cap

- [ ] 1.1 Write `testing/FR-904/S2` in `packages/gatehouse/test/gatehouse/tests/watch_test.exs`, then let the lane runner pass a lane killed over the cap after a summary with 0 failures, recording one alert. {tokens: 30000} {tier: standard}
  Verify: `lagrange-lane-run lagrange files:packages/gatehouse/test/gatehouse/tests/watch_test.exs --wait 7000` green.

## 2. deps_drift from the cache

- [ ] 2.1 {later: docs/agents/later.md a person names the gate that carries the step and allocates its id} Run the drift check with `HEX_OFFLINE=1` from the hex cache before compile and tests.
