## 1. Leave a live run's entry to the run

- [x] 1.1 Write `coding-loop/FR-2070/S2` first in `packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs`, then leave out the entries of a live owner in `packages/lagrange_loop/lib/lagrange/loop/train.ex`. {tokens: 8000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/land_handoff_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/train.ex -- the condition on the entry's owner is left out
  Caught-by: packages/lagrange_loop/test/lagrange/loop/land_handoff_test.exs -- "a failed entry whose run still lives stays in the queue with its lane"
