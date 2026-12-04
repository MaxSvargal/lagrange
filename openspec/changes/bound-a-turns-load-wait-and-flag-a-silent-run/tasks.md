## 1. The load wait

- [x] 1.1 Write `coding-loop/FR-884/S1`, `coding-loop/FR-885/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/load_wait_bound_test.exs` (a scripted load reader, clock and sleep, as `packages/lagrange_loop/test/lagrange/loop/accounts_test.exs` drives `take/4`); all are red on the base, whose load branch records nothing and never ends. Then report and bound the load branch of `take/4` in `packages/lagrange_loop/lib/lagrange/loop/accounts.ex`, end the run `waiting` with reason `load` in `packages/lagrange_loop/lib/lagrange/loop/runner.ex` and restart it on lift in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D1, D2). Verify the new file and `accounts_test.exs` pass. Oracle: an end that opens an ask fails S1. {tokens: 35000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the `since` of the load branch reset on every poll, so the bound never comes
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_wait_bound_test.exs -- "coding-loop/FR-885/S1 a long load wait ends the run without an ask"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/accounts.ex -- the event recorded on every poll instead of each 30 min
  Caught-by: packages/lagrange_loop/test/lagrange/loop/load_wait_bound_test.exs -- "coding-loop/FR-884/S1 the first refusal and each half hour are recorded"

## 2. The silent notice

- [x] 2.1 Write `coding-loop/FR-886/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs`; red on the base, which has no such notice. Then open and close the notice in `packages/lagrange_loop/lib/lagrange/loop/watch.ex` (design D3). Verify the new file and `watch_test.exs` pass. Oracle: a notice opened on each tick fails S1's one-notice check. {after: 1.1} {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- the notice keyed by tick time, so a second one opens
  Caught-by: packages/lagrange_loop/test/lagrange/loop/silent_run_test.exs -- "coding-loop/FR-886/S1 a silent run is flagged once"

## 3. Gates

- [ ] 3.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate bound-a-turns-load-wait-and-flag-a-silent-run --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000}
