## 1. Seed

- [x] 1.1 Write testing/FR-1507/S1 and S2 in `test/claude_plugin_session_start_test.exs` beside the FR-1307 cases, with a main checkout and a linked worktree. Then clone the missing directories in `session-start.sh` after the FR-1307 link step. Oracle: without the change the worktree holds no `deps`. {tokens: 20000}
  Verify: `mix test test/claude_plugin_session_start_test.exs` (in packages/gatehouse_openspec) passes, placing the contract's scenarios (S1–S2).
  Fault-injection: packages/gatehouse_openspec/priv/claude_plugin/scripts/session-start.sh -- the seeding loop clones nothing from the main checkout
  Caught-by: packages/gatehouse_openspec/test/claude_plugin_session_start_test.exs -- "testing/FR-1507/S1 a bare worktree is seeded from the main checkout"

## 2. Gates

- [x] 2.1 `mix precommit` green; `mix openspec.check` clean. {tokens: 5000} {no-behavior: gate runs; no logic}
