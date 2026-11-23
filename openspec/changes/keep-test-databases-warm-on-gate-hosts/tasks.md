## 1. Warm servers (`testing/FR-1498`)

- [ ] 1.1 Write `testing/FR-1498/S1` and `S2` first in `packages/lagrange_test_kit/test`, red on the base (a new container per own run, a fixed idle watch). Then add the idle setting, the pool with its claim lock and expiry, and the role's account variable. Oracle: removing the server at run end keeps S1 red. {tokens: 60000}
  Verify: `mix test --include integration_docker packages/lagrange_test_kit/test/lagrange_test_kit/database_pool_test.exs` passes, red on the base.
  Fault-injection: `remove_server/1` called at run end
  Caught-by: testing/FR-1498/S1

## 2. Gates

- [ ] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
