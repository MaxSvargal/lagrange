## 1. Setup proposes the preparation

- [x] 1.1 Write `coding-loop/FR-654/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/prepare_signs_test.exs` over temporary projects; they are red on the base, where no reader exists. Then add `Lagrange.Loop.PrepareSigns` (the proposal of a root, `nil` when none is due) and print its line from the `setup` branch of `mix lagrange.loop`. Oracle: matching the alias name anywhere in `mix.exs` text (a comment, `assets.build.css`) proposes for S3's first project. {tokens: 40000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/prepare_signs_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/prepare_signs.ex -- matching `assets.build` anywhere in the `mix.exs` text
  Caught-by: packages/lagrange_loop/test/lagrange/loop/prepare_signs_test.exs -- "no alias, or a written prepare:, proposes nothing" (`coding-loop/FR-654/S3`)

## 2. Gates

- [x] 2.1 Run `mix precommit` (Bash timeout 600000), `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate propose-a-products-slot-preparation-at-setup --strict`. Verify that each exits 0. {tokens: 10000} {no-behavior: gate runs; no logic}
