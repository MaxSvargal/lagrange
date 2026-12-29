## 1. Holder on the seat items (`coding-loop/FR-10156`)

- [x] 1.1 Write `coding-loop/FR-10156/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/seat_wait_cause_test.exs`; then add `holder/1` to `packages/lagrange_loop/lib/lagrange/loop/seat.ex`, append its text to the seat-idle and seat-busy reasons and put it in their data, and pass the waiting lines from `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D1, D2). Fault-injection plan: pick the holder by name only (caught by S1, the dependency line and the two-change count); drop the text from the reason (caught by S2). {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex:304 -- picked the holder by name only; then dropped its text from the seat-idle reason
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_wait_cause_test.exs:29 -- S1 failed under the first and S2 under the second
  Notes: landed before this record; the faults were injected again on 2026-12-30.

## 2. Gates

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix compile --warnings-as-errors` in `packages/lagrange_loop`, `mix format --check-formatted`, `mix openspec.check` and `openspec validate name-the-lock-holder-in-the-seat-alarms --strict`. Verify each exits 0. {tokens: 10000} {tier: gate}
