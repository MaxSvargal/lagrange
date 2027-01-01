## 1. Admit by what runs take

- [x] 1.1 Write `deployment/FR-12307/S3` and the row with a kill of `S1` first in `packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs`, then keep the unit's result in the run log and the row of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_lane_gate_anon_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the unit starts with `--quiet` again
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs -- a run the host ended for memory is recorded as one, not as a red
- [x] 1.2 Write `deployment/FR-12301/S4` first in the same test file, then count a light run of a new kind at the repository's whole light runs. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_lane_gate_anon_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- cut runs count among the repository's light runs
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs -- the first run of a kind counts as the light runs of its repository
- [x] 1.3 Write `testing/FR-12282/S2` first in `packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs` and its rows in `packages/lagrange_host/test/loop_host_lane_gate_mem_pressure_test.exs`, then charge the growth that can come at once in `packages/gatehouse/lib/gatehouse/heavy_run/room.ex` and the gate alike. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_run/room_group_test.exs` and `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_lane_gate_mem_pressure_test.exs` are green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/room.ex -- the shortfalls over the reserve are not charged
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat
