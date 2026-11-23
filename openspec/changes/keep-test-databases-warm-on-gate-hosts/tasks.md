## 1. Warm servers (`testing/FR-1498`)

- [x] 1.1 Write `testing/FR-1498/S1` and `S2` first in `packages/lagrange_test_kit/test`, red on the base (a new container per own run, a fixed idle watch). Then add the idle setting, the pool with its claim lock and expiry, and the role's account variable. Oracle: removing the server at run end keeps S1 red. {tokens: 60000}
  Verify: `mix test --include integration_docker packages/lagrange_test_kit/test/lagrange_test_kit/database_pool_test.exs` passes, red on the base.
  Verified 2026-11-23 from `packages/lagrange_test_kit`: `database_pool_test.exs` 3 of 3 with `--include integration_docker`, with `database_sizes_test.exs`, `database_old_pin_test.exs` and `kit_containers_test.exs` 14 of 14. On the base S1 failed at the first `close/1` (the account's containers `[]`, the server removed) and S2 failed, `server_args/5` undefined: the watch took no setting. The pool's cap is `LAGRANGE_TEST_SERVER_POOL` (2 when unset; the role writes `lagrange_loop_heavy_runs` times 2), since `LAGRANGE_TEST_POOL_SIZE` already names the repo pool. The role writes both variables to `~/.config/environment.d/61-lagrange-test-pg.conf`.
  Fault-injection: `remove_server/1` called at run end
  Caught-by: testing/FR-1498/S1 (`assert containers(ctx.account) == [first.server.id]`, left `[]`)

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000}
  Verified 2026-11-23: `mix precommit` exit 0, green on base main at aacd5e92a, tree ba4dbd7f6007; `mix openspec.check` exit 0, its warnings (cited ids lowered, person files, scr status, the `docs/agents/testing*.md` byte ceiling) all held on the base.
