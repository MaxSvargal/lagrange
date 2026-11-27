## 1. Follow (target: no loop code missing for more than 2 hours)

- [ ] 1.1 Write first `packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs` for `coding-loop/FR-966/S1` to `S4` with a fixture checkout and followed branch in temporary git repositories, a land log, a fake units module that records `systemd-run` calls, and a compile command a test switch makes fail; red on the base, whose watch moves no checkout. Then add `Lagrange.Loop.CodeFollow`, the `code_paths:` key in `Lagrange.Loop.Config` and the call in the watch tick (design D1, D2). Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/code_follow_test.exs` passes. {tokens: 45000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- restart while a turn is live
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a landing of loop code is followed after the turn"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- move on any landing, ignoring `code_paths:`
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a landing that touches no loop code moves nothing"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- restart after a failed compile
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a failed compile restarts nothing"

## 2. Lag (target: checkout_lag_hours of loop code at most 2)

- [ ] 2.1 Write first `packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs` for `coding-loop/FR-967/S1` and `S2`; red on the base, whose status has no lag line. Then add the lag line and metrics to `Lagrange.Loop.Status` and the `checkout-lag:` item to the watch (design D3). Verify the test passes. {after: 1.1} {tokens: 25000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/status.ex -- count hours from the newest missing commit
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs -- "the lag line counts commits and hours"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/status.ex -- never close the item
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs -- "no lag, no item"

## 3. Gates and measurement

- [ ] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate follow-each-landing-of-loop-code-in-the-loop-checkout --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000}
- [ ] 3.2 {needs: host dev1} One week after the loop host runs 2.1, record per day the largest `checkout_lag_commits` and `checkout_lag_hours` of loop code and the merge waves of loop fixes run by hand, in design.md `## Evidence` as MEASURED against 399 commits, about 60 hours and 4 waves. {after: 3.1} {no-behavior: a measurement} {tokens: 4000}
