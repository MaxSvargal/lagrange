## 1. Land what a working lane has finished

- [x] 1.1 Write `coding-loop/FR-12414/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs`, then offer the tip of a working lane in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- the pass ships `lane/NAME` instead of the commit id
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "a working lane's ticked commit is shipped by its id, once, and nothing of the lane changes"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- `offered?` is always false
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "a refused tip is not relaunched and is offered again when the lane commits"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- `ticks?` is always true
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "a working lane with no newly ticked task, or whose report ended, is not offered"
- [x] 1.2 Write `coding-loop/FR-12414/S4` first, then look for lanes in the checkouts of the loops: on the host the steward runs in a clone of its own, so no working lane was offered. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_handback_land_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex -- `trees` leaves out the checkouts of the loops
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_handback_land_test.exs -- "the steward's own clone ships a lane only the loops' checkout holds"
