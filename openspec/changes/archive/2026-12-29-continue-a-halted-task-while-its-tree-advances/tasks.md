## 1. Count each call and continue while the tree advances

- [x] 1.1 Write `coding-loop/FR-376/S3` in `packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs` over the fixture `test/fixtures/loop/streams/reused_message_id.jsonl`, and `S4` and `S5` in `session_spend_test.exs` with a scripted agent that reuses one message id; S3 and S4 are red. Then key a call by design D1 in `Stream.call/1`, `Stream.calls/1`, `Agent.Cli` and the runner's spend counter. Verify S1 to S5 and `coding-loop/FR-052/S4`. Oracle: a key of the message id alone folds the probe's two calls into one and fails S3, S4 and S5. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the turn's `on_call` stored `elem(key, 0)`, the message id alone, in its seen set, so calls that reuse an id counted once against the spend
  Caught-by: packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs:58 -- "calls that reuse one message id each count against the cap"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/agent/stream.ex -- `calls/1` folded events by the message id alone (`key = id`), keeping the last usage per id
  Caught-by: packages/lagrange_loop/test/lagrange/loop/agent/stream_test.exs:32 -- "a message id the CLI reuses across two calls is two calls" (and session_spend_test.exs:82 "a turn halted at the budget peaks at the context that halted it", :58)
  Note: S5's peak half passes on the base too, since the last usage of a folded id is the halting call's; its input sum is what the fault breaks.
- [x] 1.2 Write `coding-loop/FR-377/S2` to `S4` in `packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs`; S2 and S4 are red. Then decide a note-less `hard` halt by designs D2 and D3 in `Runner.overflowed/7`. Verify S1 to S4 and the other overflow tests unedited. Oracle: a rule that skips the tree test continues S3; one that keeps the findings test parks S4. {tokens: 40000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the "moved no line" clause of `overflowed/7` never matched, so a halted session that left the tree as it found it continued
  Caught-by: packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs:70 -- "a halted session that moved no line asks"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- the continue clause kept `and kept_ok`, so three blocking findings over `repairs: 1` parked `choose`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs:89 -- "blocking findings on the kept tree do not stop the continue"
  Note: S3 was red on the base too (it continued); the old S2 test, which parked on the second halt, is rewritten for the modified scenario S2 (trailer `Test-Rewrite:`). The whole `lagrange_loop` suite passes: 532 tests.
- [x] 1.3 Set `session_tokens: 400_000` in the `loop:` section of the repository's `.gatehouse.exs` (design D4). Verify `mix lagrange.loop plan` or the config load accepts it. {no-behavior: configuration value}

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate continue-a-halted-task-while-its-tree-advances --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
