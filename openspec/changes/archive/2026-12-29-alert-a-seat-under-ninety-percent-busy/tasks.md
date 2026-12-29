## 1. The item

- [x] 1.1 Write `coding-loop/FR-2132/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs` with recorded idle rows and a fake clock; S1 is red on the base. Then add the 60-minute share and the `seat-busy` item to `packages/lagrange_loop/lib/lagrange/loop/seat.ex`. Fault-injection plan: ignore `no_work` minutes (caught by S2); open an item per tick (caught by S1). {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- `busy/2` reports no `no_work` minute whatever the window holds.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs -- `coding-loop/FR-2132/S2` (an item opens).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/seat.ex -- each tick opens its own item (a key unique per tick).
  Caught-by: packages/lagrange_loop/test/lagrange/loop/seat_busy_item_test.exs -- `coding-loop/FR-2132/S1` (not one `seat-busy:mac` item) and `S3`.
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/seat_busy_item_test.exs` green.

## 2. Figures and gates

- [x] 2.1 {no-behavior: a measurement} {needs: host 178} Seven days after 178's loop store records its first `seat_tick` event (after `count-a-seat-on-a-host-without-lanes` 1.1 runs there, or 178's inventory row sets `lanes`), count the seat-hours of those 7 days with a share under 90% and no `no_work` minute, from `mix lagrange.loop metrics`, as `MEASURED <date>` in `docs/agents/measurements.md`, with the date of the first tick. Verify: the figure, the first tick's date and the command are written there. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}
  Reworded by `scr/001-the-loop-host-records-no-seat-ticks-to-measure.md` (accepted 2026-12-11).
- [x] 2.2 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate alert-a-seat-under-ninety-percent-busy --strict`. Verify each exits 0. {tokens: 10000}
  Verified 2026-12-11: `mix gatehouse.openspec.ids` exit 0 (id collisions: 0), `mix openspec.check` exit 0, `openspec validate alert-a-seat-under-ninety-percent-busy --strict` valid.
