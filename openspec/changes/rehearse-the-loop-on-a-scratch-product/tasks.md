## 1. Scratch product and scripted CLI (`testing/FR-12192`)

- [ ] 1.1 {tier: standard} {tokens: 40000} Write `testing/FR-12192/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/scratch_product_test.exs`; then add `packages/lagrange_loop/lib/lagrange/loop/stand/scratch_product.ex` (seeded changes, task payloads, scripts) and `packages/lagrange_loop/lib/lagrange/loop/stand/rh_cli.ex` (`rh-claude`: per-key turn count, actions, reviewer pass, env probe).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/rh_cli.ex -- the turn counted by one global counter instead of per change, task list and role.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/scratch_product_test.exs -- `testing/FR-12192/S2` (the parallel first turns read each other's count; the `fail` turn plays `edit`).
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/scratch_product_test.exs` green on a seat.
- [ ] 1.2 {tier: standard} {tokens: 30000} Write `testing/FR-12192/S3` first in the same test file; then give `packages/lagrange_loop/lib/lagrange/loop/stand/world.ex` the `cli:` option: coder and reviewer through `Lagrange.Loop.Agent.Cli` with that executable.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/stand/world.ex -- `cli:` ignored, the world keeps `WorldCoder`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/scratch_product_test.exs -- `testing/FR-12192/S3` (no probe for any change).
  Verify: as 1.1.
