## 1. Follow (target: no loop code missing for more than 2 hours)

- [x] 1.1 Write first `packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs` for `coding-loop/FR-966/S1` to `S4` with a fixture checkout and followed branch in temporary git repositories, a land log, a fake units module that records `systemd-run` calls, and a compile command a test switch makes fail; red on the base, whose watch moves no checkout. Then add `Lagrange.Loop.CodeFollow`, the `code_paths:` key in `Lagrange.Loop.Config` and the call in the watch tick (design D1, D2). Verify `cd packages/lagrange_loop && mix test test/lagrange/loop/code_follow_test.exs` passes. {tokens: 45000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- restart while a turn is live
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a landing of loop code is followed after the turn"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- move on any landing, ignoring `code_paths:`
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a landing that touches no loop code moves nothing"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/code_follow.ex -- restart after a failed compile
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- "a failed compile restarts nothing"
  Verify: on the base (705650d01 plus the test file), the 178 lane gate `precommit-step:affected` failed S1 (the checkout stayed at A after the second tick), S3 and S4 (no `code-follow:` item); S2 passes on the base, which moves nothing. Decision: the followed branch is `origin/green` when the checkout has it, else the base; the units module is the `:units` option of `Lagrange.Loop.CodeFollow.tick/4` (`turns/2`, `run/2`) until `Lagrange.Loop.Units` exists; the restarted unit is the watch's unit `Lagrange.Loop.ServiceUnit.name/1`; a failed compile moves the checkout back to its old head and is not tried again at the same followed head.
  Fault-injection: not run in this lane (130 runs no tests, the lane's 178 runs are capped at 3); the three plans above stand.
  Caught-by: not run; planned: packages/lagrange_loop/test/lagrange/loop/code_follow_test.exs -- S1, S2 and S4 as named above.

## 2. Lag (target: checkout_lag_hours of loop code at most 2)

- [x] 2.1 Write first `packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs` for `coding-loop/FR-967/S1` and `S2`; red on the base, whose status has no lag line. Then add the lag line and metrics to `Lagrange.Loop.Status` and the `checkout-lag:` item to the watch (design D3). Verify the test passes. {after: 1.1} {tokens: 25000}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/status.ex -- count hours from the newest missing commit
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs -- "the lag line counts commits and hours"
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/status.ex -- never close the item
  Caught-by plan: packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs -- "no lag, no item"
  Verify: on the base (705650d01 plus the test file), the 178 lane gate `precommit-step:affected` failed S1 (no `checkout:` line) and S2 (no `checkout-lag:` item); so did the editor's test hook on 130. Decision: the daily `checkout_lag_commits` and `checkout_lag_hours` are of loop code (the proposal's Metric), the largest lag in force during the day, read from one `checkout_lag` event the watch records each time the lag changes; the 6 hours are counted from the commit time of the oldest missing commit of loop code. `loop_metrics_test.exs` FR-275/S1 compares the whole day row and now names the two figures.
  Fault-injection: not run in this lane (130 runs no tests, the lane's 178 runs are capped at 3); the two plans above stand.
  Caught-by: not run; planned: packages/lagrange_loop/test/lagrange/loop/status_checkout_lag_test.exs -- S1 and S2 as named above.

## 3. Gates and measurement

- [x] 3.1 Run the lane gate on the check host, `mix openspec.check`, `mix gatehouse.openspec.ids` and `openspec validate follow-each-landing-of-loop-code-in-the-loop-checkout --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000}
  Verify: 178 `lagrange-lane-gate lagrange precommit-step:affected --commit=6aea60950 --wait` exit 0, `351 of 2101 test files selected`, `affected: passed`, both new test files in lane `lagrange_loop-r0` (`Result: 67 passed`); the one environment rerun was `cli_build_lock_test.exs:248` (`passes alone 3 times, failed under load`). On 130 over a merge of the lane at 32bb90a06 with origin/main at 7f171e103: `mix openspec.check` exit 0 (warnings only in other changes), `mix gatehouse.openspec.ids` `id collisions: 0`, `openspec validate follow-each-landing-of-loop-code-in-the-loop-checkout --strict` valid.
- [ ] 3.2 {needs: host dev1} One week after the loop host runs 2.1, record per day the largest `checkout_lag_commits` and `checkout_lag_hours` of loop code and the merge waves of loop fixes run by hand, in design.md `## Evidence` as MEASURED against 399 commits, about 60 hours and 4 waves. {after: 3.1} {no-behavior: a measurement} {tokens: 4000} {tier: standard}
