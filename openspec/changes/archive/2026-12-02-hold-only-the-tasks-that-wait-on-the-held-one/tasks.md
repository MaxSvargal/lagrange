## 1. Hold

- [x] 1.1 Write `coding-loop/FR-1984/S1` first in a runner test; red on the base, which holds 3.1. Then narrow the hold to the named and same-group tasks. Verify S1 and the existing hold tests. Oracle: holding every later task fails S1. Verify line: `coding-loop/FR-1984/S1` pass in `packages/lagrange_loop/test/lagrange/loop/wait_hold_test.exs`. {after: none} {tokens: 60000}

## 2. Gates

- [x] 2.1 Run `mix precommit` and `openspec validate hold-only-the-tasks-that-wait-on-the-held-one --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {after: 1.1} {tokens: 10000}
