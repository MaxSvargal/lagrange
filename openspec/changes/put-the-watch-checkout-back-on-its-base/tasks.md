## 1. The watch checkout is on its base, and a restart that changed nothing does not repeat (`coding-loop/FR-2258`)

- [ ] 1.1 Write `coding-loop/FR-2258/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`; S1 and S3 are red on the base, which moves only the ref of a detached checkout and exits 75 on every restart. Then put the checkout back on its base, check HEAD after the move and record the restart's pins in the item, in `packages/lagrange_loop/lib/lagrange/loop/pin.ex`, by design D1 to D3. Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pin_test.exs` green. {tier: standard}

## 2. Gates

- [ ] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
