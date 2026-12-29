## 1. The tick

- [x] 1.1 Write `coding-loop/FR-12416/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/takeable_cost_test.exs`, then answer the waits from one walk in `Lagrange.Loop.Blocked.unmet/4`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/takeable_cost_test.exs test/lagrange/loop/takeable_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/blocked.ex -- each wait on a task is asked with `lifted?/4` again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/takeable_cost_test.exs -- "more changes cost no more settings reads and any number of waits one walk of the history"
- [x] 1.2 Write `coding-loop/FR-12416/S3` first in `packages/lagrange_loop/test/lagrange/loop/train_review_test.exs`, then let the step read names. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/train_review_test.exs` is green on Linux.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train_review.ex -- the step reads `entries/2` again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/train_review_test.exs -- "a step that waits builds no patch of the range"

## 2. The class of a failure

- [x] 2.1 Write `coding-loop/FR-12417/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/failures_reread_test.exs`, then read the runner's own withdrawals in `Lagrange.Loop.Failures.class/1`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/failures_reread_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/failures.ex -- a withdrawal as done on main counts as a failure
  Caught-by: packages/lagrange_loop/test/lagrange/loop/failures_reread_test.exs -- "a loop whose run the runner withdrew as "done on main at 1234567" starts again"

## 3. The proof on the host

- [ ] 3.1 {no-behavior: a measurement} After the roll-out on the loop host, record five ticks of the Lagrange watch beside the 77 s to 197 s of 2026-12-29. {tokens: 3000} {tier: mechanical}
  Verify: the figures stand under this task.
