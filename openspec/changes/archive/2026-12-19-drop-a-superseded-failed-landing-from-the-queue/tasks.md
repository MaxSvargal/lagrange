## 1. Queue

- [x] 1.1 Write `coding-loop/FR-2070/S1` first in `packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs` (red on the base: the stuck entry stays queued), then sweep superseded failed entries in `Lagrange.Loop.Train.handed_off/2`. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_handoff_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex:223 -- a `handed_off/2` without the sweep leaves S1's failed entry queued.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs:181 -- "a failed entry a newer hand-off of its change took over leaves the queue".
