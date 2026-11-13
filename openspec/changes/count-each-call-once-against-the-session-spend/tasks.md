## 1. Count once and continue once

- [ ] 1.1 Write `coding-loop/FR-376/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/session_spend_test.exs` with a fake agent that emits three `assistant` events per message id; S1 is red, the turn halts at its first call. Then count each message id once by design D1 and name the halt kind by D2. Verify S1, S2 and the existing `coding-loop/FR-285/S1`. Oracle: a counter that adds only the first event of each call passes S1; one that counts every event halts S2. {tokens: 35000}
- [ ] 1.2 Write `coding-loop/FR-377/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/overflow_continue_test.exs`; S1 is red with outcome `choose`. Then choose `continue` for a note-less `hard` halt by design D3. Verify S1, S2 and the existing overflow tests unedited. Oracle: a rule that continues every note-less halt fails S2's "no third turn"; one that continues a `total` halt fails `coding-loop/FR-376/S1`. {tokens: 35000}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate count-each-call-once-against-the-session-spend --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
