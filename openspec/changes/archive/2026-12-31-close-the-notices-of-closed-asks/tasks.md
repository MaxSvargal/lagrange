## 1. The notice ends with its cause

- [x] 1.1 Write `coding-loop/FR-12431/S4` in `packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs`, then let `Lagrange.Loop.Inbox.clear/2` close the notice of a closed ask by its rule. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/an_open_item_ends_with_its_reason_test.exs test/lagrange/loop/inbox_class_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- three faults, one run each: the notice left out of the items that end with their change; only what came after the notice counts, not after its ask; the reset time read from an ask's own text only
  Caught-by: packages/lagrange_loop/test/an_open_item_ends_with_its_reason_test.exs -- "a notice of a closed ask ends with the cause of the ask"
