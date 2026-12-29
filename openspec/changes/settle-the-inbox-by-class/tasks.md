## 1. One row per cause

- [ ] 1.1 Write `coding-loop/FR-12419/S1` first in `packages/lagrange_loop/test/lagrange/loop/inbox_class_test.exs`; red on the base, which opens 42 rows. Then key `Inbox.waits/2` on the cause and give `status` the count. {tokens: 30000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/inbox_class_test.exs` green.
  Fault-injection plan: the key made of the change again; S1 fails.

## 2. Conditions that are over

- [ ] 2.1 After 1.1, write `coding-loop/FR-12431/S1` and `S2` first in the same file; red on the base, where `Inbox.clear/1` leaves the person's rows and `Inbox.close_ended/1` reads one checkout. Then widen both filters and call them from the tick. {tokens: 40000} {tier: standard}
  Verify: the test file green.
  Fault-injection plan: the reset time ignored, then the filter on `repo_root` put back; S1 and S2 fail.

## 3. A class in one call

- [ ] 3.1 After 2.1, write `coding-loop/FR-12432/S1` and `S2` first in the same file. Then add `--match`, `--dry-run` and `--apply` to `decide`, as one filter and one bulk update. {tokens: 40000} {tier: standard}
  Verify: the test file green.
  Fault-injection plan: `--dry-run` applies; the person's items not left out; S1 and S2 fail.

## 4. Host

- [ ] 4.1 {no-behavior: a measurement} Read the Metric's figure on the loop host on two days. {tokens: 3000} {tier: standard}
