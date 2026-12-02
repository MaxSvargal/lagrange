## 1. Liveness

- [x] 1.1 Write `coding-loop/FR-1985/S1` first in a hand-back test with a dead pid; red on the base, which answers "is live". Then ask `Gc.alive?/1` in hand-back, reap and the start check. Verify S1 and the existing gc tests. Oracle: testing only the outcome fails S1. Verify line: `coding-loop/FR-1985/S1` pass in `packages/lagrange_loop/test/lagrange/loop/dead_loop_test.exs`. {after: none} {tokens: 60000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate end-a-loop-whose-process-is-gone --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}
