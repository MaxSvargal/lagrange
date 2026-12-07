## 1. Seed

- [x] 1.1 Write `coding-loop/FR-2069/S1` first in `packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs` (red on the base: `File.CopyError`, `permission denied`), then make `Lagrange.Loop.Warm.link_file/2` remove a file at the target and link again before it copies. {tokens: 20000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/warm_seed_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/warm.ex:430 -- a `link_file/2` that copies on the first failed link raises `File.CopyError` on S1's read-only target.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/warm_seed_test.exs:34 -- "a read-only file already in the slot is replaced by the seed's".
