## 1. Code

- [x] 1.1 Write `coding-loop/FR-1951/S1` first in `packages/lagrange_loop/test/lagrange/loop/preflight_test.exs`, then link the shipped schemas into the extract in `Lagrange.Loop.Preflight`. {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/preflight.ex -- the extract no longer links the shipped schemas
  Caught-by: packages/lagrange_loop/test/lagrange/loop/preflight_test.exs -- "a change on a shipped schema validates with no schemas in the repository"

## 2. Gates

- [x] 2.1 Run the gates for `lagrange_loop`. {tokens: 5000} {no-behavior: gate runs; no logic}
