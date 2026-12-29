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

## 2. The health jobs (`deployment/FR-9365`)

- [x] 2.1 Write `deployment/FR-9365/S1` and `S2` in `packages/lagrange_host/test/loop_host_agent_share_test.exs`; S1 is red on the base, which grants the whole tree each pass. Then stamp each tree in `lagrange-agent-share-access`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_agent_share_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-agent-share-access -- the stamp is never read, so every pass grants the whole tree
  Caught-by: packages/lagrange_host/test/loop_host_agent_share_test.exs -- `deployment/FR-9365/S1` (six `setfacl` calls with nothing changed)
- [x] 2.2 Write `deployment/FR-9365/S3` in `packages/lagrange_host/test/loop_host_health_loop_checkout_test.exs` and `S4` in `packages/lagrange_host/test/loop_host_mix_test.exs`, red on the base. Then keep the ahead count under the hash of `HEAD` and the mirror's refs, and read `LAGRANGE_MIX_COMMITTED` in `lagrange-mix`. {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_health_loop_checkout_test.exs test/loop_host_mix_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-mix -- `LAGRANGE_MIX_COMMITTED` is ignored, so the work tree is added
  Caught-by: packages/lagrange_host/test/loop_host_mix_test.exs -- `deployment/FR-9365/S4`
- [x] 2.3 Write `deployment/FR-9365/S5` in `packages/lagrange_host/test/loop_host_health_test.exs` and `S6` in `packages/lagrange_host/test/host_converge_tags_test.exs`, red on the base. Then pace the timer from the end, run the pass at idle I/O and tag the health tasks. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_health_test.exs test/host_converge_tags_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-health.timer.j2 -- `OnUnitActiveSec`
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/main.yml -- no `health` tag
  Caught-by: packages/lagrange_host/test/loop_host_health_test.exs -- `deployment/FR-9365/S5`; packages/lagrange_host/test/host_converge_tags_test.exs -- `deployment/FR-9365/S6`
- [x] 2.4 Write `deployment/FR-9365/S7` in `packages/lagrange_host/test/loop_host_left_mix_test.exs`, red on the base, where host 130 kept the shim of 2026-12-06 because `nobuild.yml` is skipped without a check host. Then renew a shim that is there in `tasks/left_mix.yml`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_left_mix_test.exs test/host_converge_tags_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/tasks/left_mix.yml -- the copy no longer asks whether a shim is there
  Caught-by: packages/lagrange_host/test/loop_host_left_mix_test.exs -- `deployment/FR-9365/S7` (a host that never had a shim gets one)
