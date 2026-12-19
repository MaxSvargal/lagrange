# Tasks

Orchestrator order of 2026-12-19 (lane lgpinrt-1219); see proposal.md for the evidence.

## 1. The runtime the pin names

- [ ] 1.1 The watch on a runtime copy switches it to the pinned commit (`coding-loop/FR-10244`). Verify: `mix test test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/pin.ex -- `running/2` read the lock's pin under a runtime copy; the watch on copy A behind pin B read B and never switched
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10244/S3 the watch on a runtime copy runs the copy's commit, not the lock's
- [ ] 1.2 Status and the brief show the running commit beside the pin; a gap over 30 minutes opens `runtime-lag` (`coding-loop/FR-10245`). Verify: `mix test test/lagrange/loop/runtime_test.exs` in packages/lagrange_loop green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/runtime.ex -- `@lag_s` made 3600; the 31-minute gap opened no item
  Caught-by: packages/lagrange_loop/test/lagrange/loop/runtime_test.exs -- coding-loop/FR-10245/S1 status and the brief show the running commit beside the pin; a long gap asks
- [ ] 1.3 A changed runtime or settings ends a refusal's backoff (`coding-loop/FR-10246`). Verify: `mix test test/lagrange/loop/watch_refusal_test.exs` in packages/lagrange_loop green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/refusals.ex -- `after_runtime/2` returned the query unfiltered; the held change stayed held after the settings change
  Caught-by: packages/lagrange_loop/test/lagrange/loop/watch_refusal_test.exs -- coding-loop/FR-10246/S1 changed settings end the backoff of an identical refusal
