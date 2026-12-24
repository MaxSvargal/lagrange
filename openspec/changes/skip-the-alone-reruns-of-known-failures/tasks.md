Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. The skip (`testing/FR-1509`)

- [x] 1.1 Write `testing/FR-1509/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/known_failures_rerun_test.exs` with a fake table and a lane log naming two failed tests; S1 is red on the base. Then read `known_failures/1` through `call/4` in `retry_failures/5` and skip its names (design D1, D2). Verify S1, S2 and the existing rerun tests. Oracle: dropping a known failure from the failed set passes S1's rerun assertion and fails its failed-set assertion. {tokens: 30000}
  Verified: 2026-11-25, S1 and S2 pass, S1 red on the base; red_stop, lanes_alone, lanes, lanes_rerun_compile, host_difference and nightly_base_findings pass. lanes_stop_queue S1 times out under load 95, on the base too.
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- dropped the known failures from the tests `retry_failures/6` returns as failing alone
  Caught-by: packages/gatehouse/test/gatehouse/tests/known_failures_rerun_test.exs -- "a listed failure is not rerun and stays failed"

## 2. Axonn

- [ ] 2.1 {no-behavior: product follow-up} After the pin carrying 1.1 lands in Axonn, the Axonn change `trim-the-slow-axonn-tests` adds `Ops.Lanes.known_failures/1`. Verify that change names this one. {tokens: 5000} {tier: standard}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1, read two full Axonn prepush logs on the 217 check host after the pin: rerun lines for ledgered tests and the rerun phase (step end minus the last tick). Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate skip-the-alone-reruns-of-known-failures --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}