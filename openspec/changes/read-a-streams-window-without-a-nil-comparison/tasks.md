## 1. The window read

- [x] 1.1 Build the window's filter without the nil branch when the stream was never lifted; write "a stream never lifted reads its window without comparing to nil" in `packages/lagrange_loop/test/lagrange/loop/stream_cost_test.exs`; verify it and the `coding-loop/FR-031` tests pass (8 tests, 0 failures); oracle: the old `is_nil(^since) or inserted_at > ^since` filter prints the warning and fails the new test.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate read-a-streams-window-without-a-nil-comparison --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
