## 1. Retry

- [x] 1.1 Write `coding-loop/FR-2143/S1` first in `packages/lagrange_loop/test/lagrange/loop/failed_triage_test.exs` (red on the base: the first tick names no wait line), then pass the in-progress ids to `Failures.held/4` in `Lagrange.Loop.Watch` and class a failed `prepared` event `transient` in `Lagrange.Loop.Failures`. {tokens: 30000}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failed_triage_test.exs test/lagrange/loop/failed_wait_line_test.exs test/lagrange/loop/watch_failed_retry_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- a watch that passes only the approved ids leaves S1's first tick with no wait line.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/failures.ex -- a class reader without the `prepared` clause makes S1 wait on the six-hour merits retry.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/failed_triage_test.exs -- "an in-progress change whose slot failed to prepare is retried".
