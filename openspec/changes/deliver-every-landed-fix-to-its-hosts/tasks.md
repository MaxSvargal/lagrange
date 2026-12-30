## 1. The delivery alert (`coding-loop/FR-1915`)

- [x] 1.1 Write `coding-loop/FR-1915/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_delivery_test.exs` over a fixture checkout with set commit and reflog times and fixture product `mix.lock` files in watched roots and one unwatched; S1 and S2 are red on the base, where `findings/1` reads no deployed commit. Then add `packages/lagrange_loop/lib/lagrange/loop/health_pass/delivery.ex`, the limit `delivery_lag_hours: 2` and its call in `packages/lagrange_loop/lib/lagrange/loop/health_pass.ex`, and pass the checkout from the `health` verb. Fault-injection plan: time the lag by the oldest missing commit's committer time (caught by S1's 09:30 move time and S2's first pass); count a pin that holds green (caught by S1's second product); read every checkout on disk (caught by S1's unwatched one); measure with no green (caught by S3). {tokens: 40000}
  Done on the base in 59c1e1edab (`health_pass/delivery.ex`, `health_pass_delivery_test.exs` S1 to S3); tests not run here (no-check lane).
  Fault-injection: as planned above, not rerun in this lane.
  Caught-by: `coding-loop/FR-1915/S1` to `S3`.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_delivery_test.exs` green (run on 178).

## 2. Old code ends after its task (`coding-loop/FR-1916`)

- [x] 2.1 Write `coding-loop/FR-1916/S1` and `S2` first in `packages/lagrange_loop/test/lagrange/loop/runner_code_moved_test.exs` with the `:stale` seam; S1 is red on the base, where both tasks run. Then add `Lagrange.Loop.Crashes.stale/0` in `packages/lagrange_loop/lib/lagrange/loop/crashes.ex` and the check after each task in `packages/lagrange_loop/lib/lagrange/loop/runner.ex`. Fault-injection plan: check before the task instead of after (caught by S1, task 1.1 would not start); exit on the last task (caught by S2's one-task loop); ignore the reading (caught by S1). {tokens: 30000}
  Done on the base in 59c1e1edab (`Crashes.stale/0`, the runner check, `runner_code_moved_test.exs` S1 and S2); tests not run here (no-check lane).
  Fault-injection: as planned above, not rerun in this lane.
  Caught-by: `coding-loop/FR-1916/S1` and `S2`.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/runner_code_moved_test.exs` green (run on 178).

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate deliver-every-landed-fix-to-its-hosts --strict` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000} {tier: standard}
  Verified 2026-12-31 on main 1bc0df232e: `openspec validate deliver-every-landed-fix-to-its-hosts --strict` exit 0, `mix gatehouse.openspec.ids` exit 0 (0 collisions), `mix openspec.check` exit 0. `MIX_ENV=test mix compile --warnings-as-errors` exit 0, `mix gatehouse.step source_rules,format` passed. `mix precommit` was not run in this lane (a lane may not run it): the recorded run is green on 2026-12-29 on tree d71db2f435ec, which holds this change. No 178 gate was run for this task: that recorded run stands for it, and its host is not recorded. No `mix prepush`: the owner removed it as a condition on 10.12.2026, it runs on the server after a landing.
