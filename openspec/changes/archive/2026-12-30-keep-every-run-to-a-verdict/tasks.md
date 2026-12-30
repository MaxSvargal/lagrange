## 1. A started run survives to a verdict

- [x] 1.1 (a) Class a loop unit's end from its journal tail (`Crashes.unit_class/2`) and let a change whose newest loops the host or its build ended wait the crash backoff and start again, outside the orphan limit (`Watch.ran/3`, `coding-loop/FR-015`, `coding-loop/FR-324`).
  Verify: `test/lagrange/loop/watch_orphan_test.exs` "a change orphaned by a busy or broken host waits out a backoff and starts again, never exhausted" and `platform_crash_test.exs` "a loop unit that ended on a build or a busy host the platform owns is a platform end" pass; both failed before the fix (the change ended failed and waited for `resume --change`; `unit_class/2` was undefined).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `ran/3` counted a platform-class orphan towards `orphan_limit/2`.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_orphan_test.exs:131 -- `coding-loop/FR-015/S6` (a change orphaned by a busy or broken host is never exhausted).
- [x] 1.2 (d) Class a crash whose message names an undefined or unavailable Lagrange function, a cancelled query, a busy gate host or a file whose directory is gone as platform (`Crashes.class/3`), and keep every build a loop VM holds in `lagrange-mix` (a shared `flock` on its `.done` for the VM's life; eviction takes the exclusive lock or skips).
  Verify: `platform_crash_test.exs` "a host fault wrapped in another error, a cancelled query, a busy gate host or a vanished tree is a platform crash" and `packages/lagrange_host/test/loop_host_mix_test.exs` "a build a running loop VM holds is never evicted, an unheld old one is" pass; both failed before the fix.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- the eviction loop in `lagrange-mix` ran `rm -rf` without the lock; `host?/1` read only the disk pattern.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/platform_crash_test.exs:70 -- `coding-loop/FR-324/S3` and `deployment/FR-1676/S4`.
- [x] 1.3 (c) Make a runner commit the hook refused with "exited 0 but recorded no green verdict" once more, recording `harness_retry`; refused again, park it as a harness fault (`Runner.committed/4`, `Runner.cause/1`, `coding-loop/FR-826`).
  Verify: `commit_refusal_cause_test.exs` "a gate that exited 0 with no verdict commits on its one rerun" and "a gate with no verdict twice parks as a harness fault, never the change's red" pass; both failed before the fix (the run parked on the hook's `subject:` ask).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runner.ex -- `committed/4` returned the first no-verdict refusal.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/commit_refusal_cause_test.exs:189 -- `coding-loop/FR-826/S4`.

## 2. An answer reaches its run

- [x] 2.1 (b) Record a result for every delivery: an answer that raises records `delivery_failed` with the error (`Delivery.deliver/3`), an ended delivery unit records its last journal lines, and a delivery that waits for a slot or that the host ended waits in line without using a try (`Delivery.failed/4`, `Watch.delivery/4`, `coding-loop/FR-462`). Keep what an earlier delivery left in the worktree under `refs/loop/RUN/left-MS` before the branch switch (`Worktree.settle/2`, `coding-loop/FR-375`).
  Verify: `delivery_outcome_test.exs` (both tests) and `answer_worktree_test.exs` "what an earlier delivery left in the worktree is kept under a ref and the answer reaches its run" pass; each failed before the fix (the raise escaped with no event; the fourth slot wait reopened the ask; the answer stopped on "restore ...: local changes would be overwritten").
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/delivery.ex -- `Delivery.failed/4` counted a `waits: true` failure towards the three tries.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/delivery_outcome_test.exs:40 -- `coding-loop/FR-462/S3` and `coding-loop/FR-375/S1`.
- [x] 2.2 (e) Resume a lane session stopped on a usage limit at once on another pool account with no hold, and move a `limited` slot turn's record off its reset while an account has room (`Sessions.pass/1` with `:accounts`; `mix lagrange.loop health` passes the profile's pool; `coding-loop/FR-013`, `coding-loop/FR-1886`).
  Verify: `sessions_test.exs` "a limit on one account never pauses a session another account has room for" and "a limited slot turn stops waiting on its reset while another account has room" pass; both failed before the fix (the session waited for the held account's reset; the record stayed `limited` with its alert).
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/sessions.ex -- `stopped/5` ignored `room/2` and waited for the reset.
  Caught-by: packages/lagrange_loop/test/lagrange/loop/sessions_test.exs:248 -- `coding-loop/FR-1886/S3`.

## 3. Gates

- [x] 3.1 Run `mix precommit` and the `lagrange_loop` and `lagrange_host` files above. Verify each exits 0. {no-behavior: gate runs}
