## 1. The item

- [x] 1.1 Write `coding-loop/FR-2132/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs` with recorded idle rows and a fake clock; S1 is red on the base. Then add the 60-minute share and the `seat-busy` item to `packages/lagrange_loop/lib/lagrange/loop/seat.ex`. Fault-injection plan: ignore `no_work` minutes (caught by S2); open an item per tick (caught by S1). {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- `busy/2` reports no `no_work` minute whatever the window holds.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs -- `coding-loop/FR-2132/S2` (an item opens).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- each tick opens its own item (a key unique per tick).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs -- `coding-loop/FR-2132/S1` (not one `seat-busy:mac` item) and `S3`.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/seat_busy_item_test.exs` green.

## 2. Figures and gates

- [ ] 2.1 {no-behavior: a measurement} Before 1.1 lands, count the seat-hours of the 7 days before with a share under 90% and no `no_work` minute, from `mix lagrange.loop metrics`, as `MEASURED <date>` in `docs/agents/measurements.md`. Verify: the figure and the command are written there. {tokens: 10000}
  Held by `scr/001-the-loop-host-records-no-seat-ticks-to-measure.md` (2026-12-11): 178 recorded no `seat_tick` event from 2026-11-13 to 2026-12-10, so the 7 days do not exist; the SCR moves the measurement to 7 days after the first tick (`coding-loop/FR-2257`, draft `count-a-seat-on-a-host-without-lanes`).
- [x] 2.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate alert-a-seat-under-ninety-percent-busy --strict`. Verify each exits 0. {tokens: 10000}
  Verified 2026-12-11: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0), `mix openspec.check` exit 0, `openspec validate alert-a-seat-under-ninety-percent-busy --strict` valid.
