## 1. Charge what comes

- [x] 1.1 Write the rows of the kind of `deployment/FR-12301/S2` first in `packages/lagrange_host/test/loop_host_lane_gate_anon_test.exs` and `loop_host_lane_gate_owed_test.exs`, then leave the largest of three rows or more out of every set `recorded_mb` of `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate` reads. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include linux_host test/loop_host_lane_gate_owed_test.exs` is green; `test/loop_host_lane_gate_anon_test.exs` runs with `--include local_play` on a host the role has not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the largest row of a kind counts again
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_owed_test.exs -- one odd run of a kind holds no new gate of it off, two do
- [x] 1.2 Write `testing/FR-12282/S3` first in `packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs`, with the same rows in `packages/lagrange_host/test/loop_host_lane_gate_owed_test.exs` and `loop_host_lane_gate_mem_pressure_test.exs`, then charge a waiting loop nothing in `packages/gatehouse/lib/gatehouse/budget.ex`, `packages/gatehouse/lib/gatehouse/heavy_run/room.ex` and the gate alike. {tokens: 25000} {tier: standard}
  Verify: `cd packages/gatehouse && MIX_DEPS_PATH="$PWD/../../deps" mix test test/gatehouse/heavy_run/room_group_test.exs` and `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include linux_host test/loop_host_lane_gate_owed_test.exs` are green; `test/loop_host_lane_gate_mem_pressure_test.exs` runs with `--include local_play` on a host the role has not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a waiting loop is charged a turn again
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_owed_test.exs -- a loop that waits owes nothing, any other owes a turn
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a loop with an unknown process beside its VM counts as waiting
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_owed_test.exs -- a loop that waits owes nothing, any other owes a turn
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a loop that runs its VM alone counts as waiting
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_owed_test.exs -- a loop that waits owes nothing, any other owes a turn
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- a loop that runs its VM alone counts as waiting
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat
  Fault-injection: packages/gatehouse/lib/gatehouse/budget.ex -- a loop with an unknown process beside its VM counts as waiting
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/room_group_test.exs -- the growth still due is counted the same for a loop, an answer, a lane and a seat
