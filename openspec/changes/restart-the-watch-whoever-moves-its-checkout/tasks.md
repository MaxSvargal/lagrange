## 1. The watch follows the checkout's own pin (`coding-loop/FR-1940`)

- [x] 1.1 Write `coding-loop/FR-1940/S1`, `S2` and `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`: a clone pulled onto a commit pinning B while the watch runs A; red on the base, where the tick neither fetches nor exits. Then compare the checkout's pin after every advance in `packages/lagrange_loop/lib/lagrange/loop/pin.ex` by design D1 and D2. Fault-injection plan: compare only on the watch's own move (caught by FR-1940/S1, no exit 75); read the running pin from the lock on every tick (caught by FR-1940/S3, no exit after the move); rewind or exit on a failed fetch (caught by FR-1940/S2, HEAD and the exit). {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pin_test.exs` green (run on 178).

## 2. Gates

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `MIX_ENV=test mix compile --warnings-as-errors`, `mix openspec.check` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
