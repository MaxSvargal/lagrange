## 1. Behaviour

- [ ] 1.1 (built on 2026-12-29 by lane lginbox-1229; tick it once the change is approved) `coding-loop/FR-12433/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs`, then the error kept from the session to the item. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/review_daily_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/review.ex -- the session's error replaced by `unknown`; the close of the earlier items dropped; the items with a report closed too
  Caught-by: packages/lagrange_loop/test/lagrange/loop/review_daily_test.exs -- "a review without a report names why in its item, and one item stands for the misses" (the first two) and "an earlier review whose report waits for a reader keeps its item" (the third)
- [ ] 1.2 (built on 2026-12-29 by lane lginbox-1229; tick it once the change is approved) `deployment/FR-12265/S1` in `packages/lagrange_host/test/loop_host_steward_test.exs`, then the two units, the log directory and the health unit's flags. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --only local_play test/loop_host_steward_test.exs` green, on a host the role did not converge.
  Fault-injection plan: `User={{ lagrange_steward_account }}` in `lagrange-review.service.j2`; S1 fails.

## 2. Host

- [ ] 2.1 {no-behavior: a measurement} After the converge, read the Metric's two figures on the loop host on two days. {tokens: 3000} {tier: standard}
