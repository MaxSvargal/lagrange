## 1. The watch checkout is on its base, and a restart that changed nothing does not repeat (`coding-loop/FR-2258`)

- [x] 1.1 Write `coding-loop/FR-2258/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`; S1 and S3 are red on the base, which moves only the ref of a detached checkout and exits 75 on every restart. Then put the checkout back on its base, check HEAD after the move and record the restart's pins in the item, in `packages/lagrange_loop/lib/lagrange/loop/pin.ex`, by design D1 to D3. Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pin_test.exs` green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex:86 -- `on_base/2` answers `:ok` without the checkout, so only the ref of a detached checkout moves as on the base.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs:232 -- `coding-loop/FR-2258/S1`, HEAD is not on `main` and the seam ran at the old commit.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex:230 -- `restart/4` exits 75 whatever the recorded pins.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs:279 -- `coding-loop/FR-2258/S3`, the second tick exits instead of holding.

- [x] 1.2 A runtime the host row declares is not compared with the pin (`coding-loop/FR-2258/S4`): RESHER's watch on 178 started nothing for three hours after a landing changed `mix.lock` on 2026-12-26. T
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runtime.ex:65 -- `declared?/2` looks for another directory, so the host's runtime is compared with the pin again.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs:312 -- `coding-loop/FR-2258/S4`, the second tick of the declared runtime holds.

## 2. Gates

- [x] 2.1 Run `mix precommit` and `mix openspec.check`. Verify each exits 0. {no-behavior: gate runs} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
