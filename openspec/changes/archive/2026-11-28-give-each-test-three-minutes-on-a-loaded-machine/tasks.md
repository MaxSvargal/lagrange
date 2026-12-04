## 1. The ceiling

- [x] 1.1 Write a test first in `packages/lagrange_test_kit/test/lagrange_test_kit/start_timeouts_test.exs`: the kit's own suite, started by `LagrangeTestKit.start/1`, runs with `ExUnit.configuration()[:timeout] == 180_000` and `[:assert_receive_timeout] == 3_000`. It is red on the base. Then set both in `start_exunit/2`, under the suite's `exunit:` option. Verify the new test. {tokens: 15000}
  Fault-injection plan: leave `timeout:` out of `start_exunit/2`; the case reads 60 000 and fails.
  Caught-by: `packages/lagrange_test_kit/test/lagrange_test_kit/start_timeouts_test.exs`.
  Fault-injection: ran the case before `timeout:` was added to `start_exunit/2`; it read 60000 against 180000 and failed.
- [x] 1.2 Pass `timeout: 180_000` to `ExUnit.start/1` in the helpers of `gatehouse`, `gatehouse_openspec`, `ops` and `lagrange_host` (outside `:local_play`), and replace the "default ceiling is 60 000 ms" bullet of `docs/agents/testing-runs.md` with the new ceiling and the owner's decision. Verify `git grep -n 'timeout: 180_000' -- 'packages/*/test/test_helper.exs' ops/test/test_helper.exs` lists the four helpers. {no-behavior: a passing test passes as before} {tokens: 10000}
  The grep lists three; `lagrange_host` picks 180_000 beside its `:local_play` five minutes, so its helper reads `else: 180_000`.

## 2. Gates

- [x] 2.1 Run `mix gatehouse.openspec.task_commit give-each-test-three-minutes-on-a-loaded-machine --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
