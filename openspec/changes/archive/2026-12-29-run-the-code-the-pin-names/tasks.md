# Tasks

Orchestrator order of 2026-12-19 (lane lgpinrt-1219); see proposal.md for the evidence.

## 1. The runtime the pin names

- [x] 1.1 The watch on a runtime copy switches it to the pinned commit (`coding-loop/FR-10244`). Verify: `mix test test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- `running/2` read the lock's pin under a runtime copy; the watch on copy A behind pin B read B and never switched
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10244/S3 the watch on a runtime copy runs the copy's commit, not the lock's
- [x] 1.2 Status and the brief show the running commit beside the pin; a gap over 30 minutes opens `runtime-lag` (`coding-loop/FR-10245`). Verify: `mix test test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runtime.ex -- `@lag_s` made 3600; the 31-minute gap opened no item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10245/S1 status and the brief show the running commit beside the pin; a long gap asks
- [x] 1.3 A changed runtime or settings ends a refusal's backoff (`coding-loop/FR-10246`). Verify: `mix test test/lagrange/loop/watch_refusal_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/refusals.ex -- `after_runtime/2` returned the query unfiltered; the held change stayed held after the settings change
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs -- coding-loop/FR-10246/S1 changed settings end the backoff of an identical refusal

## 2. The runtime follows main without a hand step (lane lgruntime-1219)

- [x] 2.1 The runtime copy keeps its origin's branches; the pin bump builds in its own build root and retries a failed tag (`coding-loop/FR-10315`). Verify: `mix test test/lagrange/loop/runtime_test.exs test/lagrange/loop/pin_bump_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runtime.ex -- `copied/3` back to `git init` and `fetch --depth 1 URL SHA`; the copy had no origin and `git fetch origin` failed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10315/S1 a declared unit with no copy gets its first one, whose refs the upgrade can fetch
- [x] 2.2 The running commit is the compiled one; a declared unit gets its first copy without a nil crash (`coding-loop/FR-10316`). Verify: `mix test test/lagrange/loop/runtime_test.exs test/lagrange/loop/watch_pin_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- `running/2` read the lock's pin; the watch under `LAGRANGE_PATH=live3bd` read B
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10316/S1 the watch runs the commit its code was compiled from, not the lock's
- [x] 2.3 The drop-in goes to the own unit and is read back; converge owns the `60-` drop-ins (`coding-loop/FR-10317`). Verify: `mix test test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop and `mix test test/loop_host_dropin_drift_test.exs` in packages/lagrange_host green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runtime.ex -- `pointed/4` without `effective/4`; the switch under `99-hand.conf` returned ok
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10317/S2 a later drop-in that overrides the copy puts the runtime drop-in back
- [x] 2.4 A failed restart of the code follow is tried again at the next tick; last-event reads are sorted and limited (`coding-loop/FR-10318`). Verify: `mix test test/lagrange/loop/code_follow_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- `tick/4` back to `:idle` at `head == target`; the second tick restarted nothing
  Caught-by: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- coding-loop/FR-10318/S1 a failed restart stays named and is tried again at the next tick
- [x] 2.5 Git calls are bounded; a failed switch leaves no copy; a switch migrates first (`coding-loop/FR-10319`). Verify: `mix test test/lagrange/loop/git_timeout_test.exs test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop green. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/git.ex -- `run/3` without `bounded/3`; the hanging fetch returned after 25 s with ok
  Caught-by: packages/lagrange_loop/test/lagrange/loop/git_timeout_test.exs -- coding-loop/FR-10319/S1 a hanging git fetch is killed at its bound
