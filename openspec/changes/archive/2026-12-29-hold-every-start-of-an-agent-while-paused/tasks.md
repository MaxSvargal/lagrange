## 1. The pause (`coding-loop/FR-12296`)

- [x] 1.1 Write `coding-loop/FR-12296/S1` to `S5` in `pause_every_start_test.exs` and `watch_lander_test.exs`, then ask `Lagrange.Loop.Watch.paused/1` at the deliveries, the review of a train and `Lagrange.Loop.MainRepair.start/3`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/pause_every_start_test.exs test/lagrange/loop/watch_lander_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/main_repair.ex -- `start/3` no longer asks `paused/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_every_start_test.exs -- "a repair of a red main waits for the lift and counts no failure"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/main_repair.ex -- `start/3` no longer asks `paused/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_every_start_test.exs -- "a review running at the pause starts no repair of its train and keeps the finding"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `train_review_start/2` no longer asks `paused/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_every_start_test.exs -- "the review of a train waits for the lift"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `deliveries/5` no longer asks `paused/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_every_start_test.exs -- "an answered run keeps its answer and gets it after the lift"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/watch.ex -- `deliveries/5` no longer asks `paused/1`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/pause_every_start_test.exs -- "a parked run the watch itself resumes waits for the lift"

## 2. A lost verdict (`coding-loop/FR-12297`, `deployment/FR-12244`)

- [x] 2.1 Write `coding-loop/FR-12297/S1`, then return `{:lost, output}` from `Gatehouse.StaticCheck.run/3` for 75, 124, 137 and 143. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/main_static_test.exs` and `cd packages/gatehouse && mix test test/gatehouse/static_check_test.exs test/gatehouse/landing_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/static_check.ex -- every non-zero exit is `{:error, output}`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/main_static_test.exs -- "static steps the host stopped judge nothing, so the tip is judged again"

- [x] 2.2 Write `deployment/FR-12244/S1`, then write no marker for 75, 130, 137 and 143 in `lagrange-green` and prove the tip again after 75 and 137. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_green_deadline_test.exs test/loop_host_green_proof_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-green -- every exit but 1 and 124 writes the marker and ends the run
  Caught-by: packages/lagrange_host/test/loop_host_green_deadline_test.exs -- "a proof the host stopped is made again at once, three times at most"

## 3. Gates

- [x] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hold-every-start-of-an-agent-while-paused --strict`. Verify each exits 0. {tokens: 5000} {tier: gate}
  Verified: the commit gate (`mix precommit`) was green on 2026-12-29 on tree d71db2f435ec, which holds this change; on that tree `mix openspec.check` exited 0, `openspec validate --strict` passed every open change and `mix gatehouse.openspec.ids` read 0 collisions.
