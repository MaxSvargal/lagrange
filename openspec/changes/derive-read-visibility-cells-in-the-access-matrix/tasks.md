## 1. Read cells

- [ ] 1.1 Write verification/FR-1402/S1 and S2 first in `packages/lagrange_resource/test/lagrange/examples/matrix_read_test.exs`: S1, a read policy that filters to `role == :owner` gives `refuse` for `:viewer` and `allow` for `:owner`; S2, a read whose `Ash.can?` says true while a preparation filters every row out fails naming the cell and both answers. Both red on the base: every read cell is `allow`. Then decide read cells by the base row (design D1). Fault-injection plan: keep deciding reads by `Ash.can?` with no row; S1's viewer reads `allow`. Second: count all rows instead of the base row's key; S1 passes on a table another cell filled. {tokens: 40000}
  Verify: `cd packages/lagrange_resource && mix test test/lagrange/examples/matrix_read_test.exs test/lagrange/examples/matrix_test.exs` green; S1 and S2 red on the base.

## 2. Gates

- [ ] 2.1 Rewrite `packages/lagrange_kernel/test/access.matrix` with `mix lagrange.examples.write`, then run `mix precommit` and `openspec validate derive-read-visibility-cells-in-the-access-matrix --strict`. {no-behavior: gate runs and a regenerated pin} {tier: standard}
  Verify: each passes.
