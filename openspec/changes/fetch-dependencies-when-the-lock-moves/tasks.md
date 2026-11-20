## 1. Fetch on a moved lock

- [x] 1.1 Write `coding-loop/FR-569/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs`; S1 and S2 red on the base. Then make `Lagrange.Loop.Pin.advance/4` take the fetch-and-restart path when the new commit's `mix.lock` differs from the checkout's, opening the `pin:<branch>` item only for a pin change or a failed fetch. `coding-loop/FR-319/S2` gets a successful fetch before its restarted tick, since the watch restarts only after the checkout moved. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/watch_pin_test.exs test/lagrange/loop/offline_fetch_test.exs` (9 tests green).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- `advance/4` compares only the Lagrange pin, as on the base (S1 and S2 red, S3 green)
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_pin_test.exs:124 -- "a moved lock with no pin fetches and restarts"
