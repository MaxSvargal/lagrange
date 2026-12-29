## 1. A full server recovers (`testing/FR-12196`)

- [x] 1.1 Write `testing/FR-12196/S1` and `S2` in `packages/lagrange_test_kit/test/lagrange_test_kit/database_full_test.exs` on a 300 MB server of the test's own name, then the replacement in `shared_server` of `packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex`. {tokens: 40000} {tier: standard}
  Verify: `mix test --only integration_docker test/lagrange_test_kit/database_full_test.exs` in `packages/lagrange_test_kit` green.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- never replace a full server, as before this change; the run raises `did not accept connections within 60 s`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_full_test.exs -- "a full server no run is connected to is replaced, and the run gets its database"
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- replace a full server without counting its clients
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_full_test.exs -- "a full server a run is connected to stays until that run ends"
- [x] 1.2 Write `testing/FR-12196/S3` in the same file, then call `make_room` before a clone with the template to keep. {tokens: 20000} {tier: standard}
  Verify: the same command, and `database_reap_test.exs` green.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- make no room before a clone, as before this change; the clone fails with `53100`
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_full_test.exs -- "templates give way to the clones of a run whose template is built"
- [x] 1.3 Write `testing/FR-12196/S4` in `packages/lagrange_test_kit/test/lagrange_test_kit/database_pool_test.exs`, then count the idle watch's clients from the process titles. {tokens: 10000} {tier: standard}
  Verify: `database_pool_test.exs` green; a full server started with `LAGRANGE_TEST_PG_IDLE_MINUTES=1` stopped itself 61 s after its last client.
  Fault-injection: packages/lagrange_test_kit/lib/lagrange_test_kit/database.ex -- count with `psql`, as before this change
  Caught-by: packages/lagrange_test_kit/test/lagrange_test_kit/database_pool_test.exs -- "counts the runs without asking the server, which refuses when it is full"

## 2. Live check

- [x] 2.1 {no-behavior: a reading on the host} Once the kit is on `main` and the hosts' seats use it, read on 178 that no run's log since then holds `53100` or `did not accept connections within 60 s` for `lagrange-test-pg` without a replacement line after it. {tokens: 5000} {tier: gate} {no-behavior: moved to verify-finished-changes-on-their-hosts}
