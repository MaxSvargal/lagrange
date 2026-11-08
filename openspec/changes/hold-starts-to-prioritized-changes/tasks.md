## 1. The hold

- [ ] 1.1 Write `coding-loop/FR-233/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/priority_hold_test.exs` through `Lagrange.Loop.Watch.decide/2`; red on `main`. Then add `Lagrange.Loop.PriorityHold` and the `unprioritized` clause and plan filter in `decide/2` by design D1 to D3. Verify S1 to S3 and the existing watch tests. Oracle: skipping on a truthy hold without checking the priority starts nothing in S1; leaving the plan filter out fails S3.
- [ ] 1.2 Write `coding-loop/FR-233/S4` and `S5` first in the same file; then add `pause` and `resume --unprioritized` to `mix lagrange.loop` and the `Holds:` block to `status` by design D4 and D5. Verify S4 and S5. Oracle: letting the generic `resume` lift every target fails S4's `lifted 0`; reading the hold in `run` fails S5.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix openspec.check` and `openspec validate hold-starts-to-prioritized-changes --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
