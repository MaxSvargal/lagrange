# Tasks

Owner order 2026-12-18 (lane lgseat-1218): a loop place is taken only by a loop that codes or gates; see proposal.md.

## 1. A held loop frees its change (`coding-loop/FR-10234`)

- [ ] 1.1 The watch ends a loop parked only on its own holds when the change has more open tasks, and starts the change; the runner skips only the held tasks; a newer loop does not supersede a held run. Verify `coding-loop/FR-10234/S1` to `S3`, `coding-loop/FR-2235/S1`, `coding-loop/FR-1945/S1`, `S2`, `coding-loop/FR-363/S1` to `S3`: `lagrange-lane-run lagrange files:packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs,packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs` green. {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex:2202 -- held_only? always false, the base rule: the change waits on its parked loop
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_keeps_work_running_test.exs:311 -- frees its change, and the change's other task starts
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/inbox.ex:582 -- a newer loop supersedes a run with no ask, as on the base
  Caught-by: packages/lagrange_loop/test/lagrange/loop/parked_task_hold_test.exs:64 -- a task held on a wait holds only itself
