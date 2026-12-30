## 1. The host

- [ ] 1.1 Write `deployment/FR-12291/S1` and `S2` first in `packages/lagrange_host/test/loop_host_timer_spread_test.exs`, then move the hourly schedules in `packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml` off minute 00 and fix the random delays. Move the waste pass off the last minute of the scratch sweep. Update the schedule in `packages/lagrange_host/test/loop_host_disk_keeper_test.exs`, `packages/lagrange_host/test/loop_host_waste_test.exs` and `packages/lagrange_host/test/loop_host_git_maintain_role_test.exs`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_timer_spread_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/defaults/main.yml:597 -- the canary started at minute 00 again
  Caught-by: packages/lagrange_host/test/loop_host_timer_spread_test.exs:52 -- it shares the minute of other heavy timers
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-seat-prune.timer.j2:8 -- the random delay was not fixed
  Caught-by: packages/lagrange_host/test/loop_host_timer_spread_test.exs:72 -- the seat prune is named
- [ ] 1.2 Write `deployment/FR-12292/S1` and `S2` first in `packages/lagrange_host/test/loop_host_self_converge_memory_test.exs`, then wait for free memory in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge` and pass the two settings in its unit. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_self_converge_memory_test.exs test/loop_host_self_converge_test.exs` is green on Linux.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge:119 -- the wait was left out
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_memory_test.exs:89 -- no line of the wait and no sleep
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-self-converge:105 -- the longest wait was not read
  Caught-by: packages/lagrange_host/test/loop_host_self_converge_memory_test.exs:103 -- the converge slept past its bound
- [ ] 1.3 Write `deployment/FR-12293/S1` first in `packages/lagrange_host/test/loop_host_health_lanes_test.exs`, then list the killed lanes in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units` and pass the directory in `packages/lagrange_host/priv/ansible/roles/loop_host/templates/lagrange-steward.service.j2`. Add the file to the list in `packages/lagrange_host/test/loop_host_health_test.exs`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_health_lanes_test.exs test/loop_host_health_test.exs test/loop_host_steward_test.exs` is green on Linux.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-health-units:144 -- a lane that runs again was not left out
  Caught-by: packages/lagrange_host/test/loop_host_health_lanes_test.exs:55 -- the running lane is listed
- [ ] 1.4 Write `deployment/FR-12294/S1` first in `packages/lagrange_host/test/loop_host_lane_score_test.exs`, then write the drop-in in `packages/lagrange_host/priv/ansible/roles/loop_host/tasks/slices.yml`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test --include local_play test/loop_host_lane_score_test.exs` is green on a host that is not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/templates/lane-.service-90-lagrange-oom.conf.j2:4 -- the score was 800
  Caught-by: packages/lagrange_host/test/loop_host_lane_score_test.exs:51 -- it is not the score of a loop run

## 2. The steward

- [ ] 2.1 Write `coding-loop/FR-12441/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/steward_killed_lane_test.exs`, then start a killed lane again in `packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex`, take `--units` in `packages/lagrange_loop/lib/lagrange/loop/commands.ex`, call a collected unit's `signal` end a kill in `packages/lagrange_loop/lib/lagrange/loop/crashes.ex`, and say so in the orchestrator skill's `references/lanes.md`. {after: 1.3} {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/steward_killed_lane_test.exs test/lagrange/loop/steward_handback_land_test.exs test/lagrange/loop/platform_crash_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:106 -- a kill already in the report was taken again
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_killed_lane_test.exs:88 -- the second pass started the lane again
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/steward/handback_land.ex:135 -- a third start in six hours was allowed
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_killed_lane_test.exs:112 -- the lane was started and no item opened
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/commands.ex:578 -- `steward` did not take `--units`
  Caught-by: packages/lagrange_loop/test/lagrange/loop/steward_repo_flag_test.exs:131 -- the pass was refused and nothing ran
