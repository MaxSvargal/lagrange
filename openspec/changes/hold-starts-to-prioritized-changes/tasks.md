## 1. The hold

- [x] 1.1 Write `coding-loop/FR-233/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/priority_hold_test.exs` through `Lagrange.Loop.Watch.decide/2`; red on `main`. Then add `Lagrange.Loop.PriorityHold` and the `unprioritized` clause and plan filter in `decide/2` by design D1 to D3. Verify S1 to S3 and the existing watch tests. Oracle: skipping on a truthy hold without checking the priority starts nothing in S1; leaving the plan filter out fails S3.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- changed the clause head `%{priority: nil}` to `%{priority: _}` in unprioritized/2
  Caught-by: packages/lagrange_loop/test/lagrange/loop/priority_hold_test.exs -- "coding-loop/FR-233/S1 a hold skips a change with no priority and starts the prioritized one"
- [x] 1.2 Write `coding-loop/FR-233/S4` and `S5` first in the same file; then add `pause` and `resume --unprioritized` to `mix lagrange.loop` and the `Holds:` block to `status` by design D4 and D5. Verify S4 and S5. Oracle: letting the generic `resume` lift every target fails S4's `lifted 0`; reading the hold in `run` fails S5.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/priority_hold.ex -- changed `@target "unprioritized"` to `@target "all"`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/priority_hold_test.exs -- "coding-loop/FR-233/S4 pause and resume round-trip: status and the inbox show the hold, resume starts the rest"

## 2. Gates

- [x] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate hold-starts-to-prioritized-changes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
