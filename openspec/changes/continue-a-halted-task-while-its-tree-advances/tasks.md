## 1. Count each call and continue while the tree advances

- [ ] 1.1 Write `coding-loop/FR-376/S3` in `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs` over the fixture `test/fixtures/loop/streams/reused_message_id.jsonl`, and `S4` and `S5` in `session_spend_test.exs` with a scripted agent that reuses one message id; S3 and S4 are red. Then key a call by design D1 in `Stream.call/1`, `Stream.calls/1`, `Agent.Cli` and the runner's spend counter. Verify S1 to S5 and `coding-loop/FR-052/S4`. Oracle: a key of the message id alone folds the probe's two calls into one and fails S3, S4 and S5. {tokens: 40000}
- [ ] 1.2 Write `coding-loop/FR-377/S2` to `S4` in `packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs`; S2 and S4 are red. Then decide a note-less `hard` halt by designs D2 and D3 in `Runner.overflowed/7`. Verify S1 to S4 and the other overflow tests unedited. Oracle: a rule that skips the tree test continues S3; one that keeps the findings test parks S4. {tokens: 40000}
- [ ] 1.3 Set `session_tokens: 400_000` in the `loop:` section of the repository's `.gatehouse.exs` (design D4). Verify `mix lagrange.loop plan` or the config load accepts it. {no-behavior: configuration value}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate continue-a-halted-task-while-its-tree-advances --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
