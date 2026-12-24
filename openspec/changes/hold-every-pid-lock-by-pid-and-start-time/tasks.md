## 1. One liveness rule

- [ ] 1.1 Write a test first in `packages/gatehouse/test/gatehouse/pid_lock_test.exs`: a holder made from a live `sleep` process is alive; the same pid with another start time is not; a holder of a pid that has exited is not; a pid alone (the old format) is alive while the pid runs. Then add `Gatehouse.PidLock`. Verify the test. {tokens: 25000}
  Fault-injection plan: drop the start-time comparison; the reused-pid case passes as alive and the test fails.
  Caught-by: the other-start-time case in `packages/gatehouse/test/gatehouse/pid_lock_test.exs`.
- [ ] 1.2 Write a test first in `packages/gatehouse/test/gatehouse/handback/slot_reuse_test.exs`: a slot whose holder file names this test's own OS pid with another start time is free to take. It is red with `kill -0`. Then move the hand-back slot, the test tmp dir, the heavy-run queue and the land lock onto `Gatehouse.PidLock`. Verify the test and the suites of `gatehouse` and `gatehouse_openspec`. {tokens: 40000}
  Fault-injection plan: keep `kill -0` in the slot; the reuse case finds the slot held and fails.
  Caught-by: `packages/gatehouse/test/gatehouse/handback/slot_reuse_test.exs`.
- [ ] 1.3 Move `gc`, the reaper, the warm build and the watch's owner check onto `Gatehouse.PidLock`, with a case in `packages/lagrange_loop/test/lagrange/loop/warm_reuse_test.exs`: a warm-build lock naming a live pid with another start time is taken over. Verify it and the loop suite. {tokens: 35000}
  Fault-injection plan: keep `kill -0` in the warm build; the reuse case waits on the stale lock and fails.
  Caught-by: `packages/lagrange_loop/test/lagrange/loop/warm_reuse_test.exs`.

## 2. Gates

- [ ] 2.1 Run `mix gatehouse.openspec.task_commit hold-every-pid-lock-by-pid-and-start-time --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000} {tier: standard}
