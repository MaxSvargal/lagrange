## 1. The three walks (`coding-loop/FR-2633`, `deployment/FR-2635`, `deployment/FR-2636`)

- [x] 1.1 Write `coding-loop/FR-2633/S1` and `S2` in `packages/lagrange_host/test/loop_host_health_seat_disk_test.exs` with a `du` wrapper that logs each call; red on the base, which runs `du` on every pass. Then keep and reprint the seat lines in `seatdisk()` of `lagrange-health-units`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_seat_disk_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units -- the cache lookup never matches a kept line, so every pass runs `du`
  Caught-by: packages/lagrange_host/test/loop_host_health_seat_disk_test.exs -- `coding-loop/FR-2633/S1` (`du` called twice)
- [x] 1.2 Write `deployment/FR-2635/S1` and `S2` in `packages/lagrange_host/test/loop_host_pool_test.exs`; S1 is red on the base, which repairs `c`. Then give the guard and the repairs of the sharing task in `tasks/repo.yml` one `walk` that prunes a settled directory three or more levels down. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_pool_test.exs test/loop_host_no_change_test.exs` green.
  The two scenarios run the task's own script, not a play: a play refuses a host holding `/etc/lagrange/host-converged`, as 178 does, so `:local_play` moved from the module to the play describes.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/repo.yml -- the prune's `-path` matches no entry, so the walk enters every directory
  Caught-by: packages/lagrange_host/test/loop_host_pool_test.exs -- `deployment/FR-2635/S1` (`c` became `0664`)
- [x] 1.3 Write `deployment/FR-2636/S1` in `packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs` with a `sleep` wrapper that logs the naps taken while the lock names the live holder; red on the base, which naps 0.1 s about 60 times. Then back `take_claim` of `lagrange-lane-gate` off with jitter under a 360 s wall bound. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_claim_lock_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the nap stays at 0.1 s
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_claim_lock_test.exs -- `deployment/FR-2636/S1` (over 10 naps)
