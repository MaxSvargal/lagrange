## 1. The ahead item

- [ ] 1.1 Write `coding-loop/FR-595/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/base_ahead_test.exs`, with a bare `server` remote in the test's tmp dir, a `.gatehouse.exs` with `handback: [host:, path:, remote: "server"]` and an `on_wait` stub that counts its runs; S1 and S2 are red on the base, where an ahead base opens nothing. Then add the check of design D1 to D4 to `Lagrange.Loop.Watch` (called after `diverged/4`), the reads to `Lagrange.Loop.Git` and the `Ahead:` line to `Lagrange.Loop.Status`. Oracle: a check that compares with the branch's upstream instead of the `handback:` remote fails S1, where the upstream equals `main`; a check that moves the branch fails S1's "keeps its commit". {tokens: 90000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/base_ahead_test.exs test/lagrange/loop/base_follow_test.exs` green, S1 and S2 red on the base.

## 2. The landing guard

- [ ] 2.1 Write `coding-loop/FR-596/S1` first in the same file, red on the base where `swap/4` moves the ref back to `origin/main`; then add the ancestry check of design D5 to `Lagrange.Loop.Land.follow/3`. Oracle: a guard placed in `swap/4` instead breaks the landing's own publish, which the existing land tests catch. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/base_ahead_test.exs test/lagrange/loop/runner_land_push_test.exs` green.

## 3. Gates

- [ ] 3.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate wake-the-orchestrator-when-local-main-is-ahead-of-the-mirror --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic} {tier: standard}
