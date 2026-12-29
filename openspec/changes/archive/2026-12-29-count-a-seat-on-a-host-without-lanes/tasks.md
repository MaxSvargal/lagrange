## 1. The fallback (`coding-loop/FR-2257`)

- [x] 1.1 Write `coding-loop/FR-2257/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/seat_lanes_fallback_test.exs` with a fake run limit and no host profile `lanes`; S1 is red on the base, where no tick is recorded. Then give `Lagrange.Loop.Seat.settings` the watch's run limit as the fallback lanes and `lanes_min`, with `lanes_from`, and record `lanes_from` in the tick. Fault-injection plan: take the limit even when the profile sets `lanes` (caught by S2); leave `lanes_min` at nil on the fallback (caught by S1's target). {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/seat_lanes_fallback_test.exs test/lagrange/loop/watch_target_test.exs test/lagrange/loop/seat_item_test.exs test/lagrange/loop/seat_busy_item_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- the run limit taken before the profile's `lanes`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_lanes_fallback_test.exs -- `coding-loop/FR-2257/S2` (lanes 6 from `limit`, not 3 from `profile`).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- `lanes_min` left nil on a seat counted at the limit.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_lanes_fallback_test.exs -- `coding-loop/FR-2257/S1` (`lanes_min` 6).
  Verified 2026-12-11: the four files green, 16 passed; S1 and S2 red on the base (0/3, `Seat.settings/3` undefined); 52 watch, seat, metrics and runway test files green, 233 passed. Decision: a seat counted at the limit gives the start rule no target (`Seat.cap/2`), so the watch keeps the limit's wait lines.

## 2. Gates and the host

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate count-a-seat-on-a-host-without-lanes --strict` and `mix precommit`. Verify each exits 0. {tokens: 10000} {tier: gate}
  Verified 2026-12-11: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0), `mix openspec.check` exit 0, `openspec validate count-a-seat-on-a-host-without-lanes --strict` valid, `mix precommit` (GATEHOUSE_BASE=daf0e09745, detached, done marker 0) passed on tree a1f786e93b1a.
- [x] 2.2 {needs: host 178} {no-behavior: a measurement} {after: 1.1} One hour after the pin carrying 1.1 runs on 178, count the `seat_tick` events of that hour in `lagrange_loop_gate.events` and record the figure here as `MEASURED <date>`, against 0. {tokens: 5000} {tier: mechanical} {no-behavior: moved to verify-finished-changes-on-their-hosts}
