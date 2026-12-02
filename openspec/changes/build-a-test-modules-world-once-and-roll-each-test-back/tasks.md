## 1. The world (target: a world module builds once and each test starts from the same rows)

- [x] 1.1 Write `testing/FR-1534/S1` to `S3` first in `packages/lagrange_test_kit/test/lagrange_test_kit/fixtures_world_test.exs`, with inner modules on `KitTest.Repo` run through `ExUnit` as `fixtures_test.exs` does. S1 is red on the base, which has no `world/2`. Then add `Fixtures.world/2` (design D1) and the per-test branch of the data case on `:lagrange_world` with the savepoint and its rollback (design D2). Fault-injection plan: skip the rollback in `on_exit`; S1's second test sees two rows and fails. Second: run the savepoint from the `setup_all` process instead of the owner; S2's second test hits the aborted transaction and fails. {tokens: 40000}
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/fixtures_world_test.exs test/lagrange_test_kit/fixtures_test.exs` green.
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs the verify command.
  Fault-injection: planned as written above, not run in this lane.
- [x] 1.2 Add the refusal of `:committing` and `:real_schemas` (design D3); covered by S3. Fault-injection plan: check only `:real_schemas`; S3's module runs its tests and fails. {tokens: 8000}
  Verify: `cd packages/lagrange_test_kit && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange_test_kit/fixtures_world_test.exs` green.
  Verify line: not run in this lane (operator no-check mode); the orchestrator runs the verify command.
  Fault-injection: planned as written above, not run in this lane.
- [x] 1.3 Document `world/2` next to `once/2` in `docs/agents/testing.md`. Verify: `mix gatehouse.step docs` green. {tokens: 4000} {no-behavior: documentation}
  Verify line: written in `docs/agents/testing-tiers.md`, Speed, beside `once/2` (where `once/2` is documented; `testing.md` indexes it). `mix gatehouse.step docs` not run in this lane (operator no-check mode).

## 2. Gates

- [ ] 2.1 Run `mix precommit` (Bash timeout 600000), `mix openspec.check` and `openspec validate build-a-test-modules-world-once-and-roll-each-test-back --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
