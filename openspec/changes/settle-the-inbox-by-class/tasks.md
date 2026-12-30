## 1. One row per cause

- [x] 1.1 Write `coding-loop/FR-12419/S1` first in `packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs`; red on the base, which opens 42 rows. Then key `Inbox.waits/2` on the cause and give `status` the count. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/inbox_class_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- the key is made of the change again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "many changes that wait on one pool are one item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- a changed list alone revises nothing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "a change that swaps places under one cause revises its list"

## 2. Conditions that are over

- [x] 2.1 After 1.1, write `coding-loop/FR-12431/S1` and `S2` first in the same file; red on the base, where `Inbox.clear/1` leaves the person's rows and `Inbox.close_ended/1` reads one checkout. Then widen both filters and call them from the tick. {tokens: 40000} {tier: standard}
  Verify: the test file green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- the reset time is ignored
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "a refusal whose limit reset closes, the person's too"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex -- the filter on `repo_root` is put back
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "an alert on a gone scope and an ask of a gone checkout close"

## 3. A class in one call

- [x] 3.1 After 2.1, write `coding-loop/FR-12432/S1` and `S2` first in the same file. Then add `--match`, `--dry-run` and `--apply` to `decide`, as one filter and one bulk update. {tokens: 40000} {tier: standard}
  Verify: the test file green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- `--dry-run` applies
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "a dry run counts a class, the act settles it"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/decide.ex -- the person's items are not left out
  Caught-by: packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs -- "the orchestrator's act leaves the person's items"

## 4. Host

- [ ] 4.1 {no-behavior: a measurement} Read the Metric's figure on the loop host on two days. {tokens: 3000} {tier: standard}
