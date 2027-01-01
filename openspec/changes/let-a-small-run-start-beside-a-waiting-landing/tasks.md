## 1. Seats

- [ ] 1.1 Let a lane run that fits beside the waiting landings start, in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`, with the scenarios of `deployment/FR-12315` in `packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs`. {tokens: 40000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_beside_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the landing's own memory is not counted beside the claim
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a lane run that fits beside the need of the landing starts, a larger one yields
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- runs admitted since the landing came count as given back
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- lane runs started beside the landing never add up to its memory
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the time of the exception is not bounded
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- after the measured time of a run, and with too few measured, every lane run yields
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- no free seat is kept for the landing
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- one free seat stays for the landing
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a landing that waits for the CPU or a seat is taken for one that waits for memory
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a landing that waits for anything but memory holds every lane run
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- every waiting landing holds every lane claim again
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a small check runs while a real landing waits, then the landing runs
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the ticket of the landing counts as a run before the lane claim
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a small check runs while a real landing waits, then the landing runs
- [ ] 1.2 Answer 75 with the line that names the limit for a run ended for memory, in the same script, with `deployment/FR-12307/S3` in `packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs` and `loop_host_lane_gate_anon_test.exs`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/loop_host_lane_gate_beside_test.exs` is green; `test/loop_host_lane_gate_anon_test.exs` runs with `--include local_play` on a host the role has not converged.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the exit of a run ended for memory stays 1
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a run the kernel ended for memory has no verdict, any other end keeps its exit
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a run ended for memory names a red step
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_beside_test.exs -- a run the kernel ended for memory has no verdict, any other end keeps its exit
- [ ] 1.3 Read that line as the harness's in `packages/lagrange_loop/lib/lagrange/loop/verdict.ex` and `gate.ex`, with `coding-loop/FR-10398/S5`. {tokens: 10000} {tier: standard}
  Verify: `cd packages/lagrange_loop && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lagrange/loop/gate_environment_test.exs` is green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/verdict.ex -- the line of a memory end is not recognised
  Caught-by: packages/lagrange_loop/test/lagrange/loop/gate_environment_test.exs -- a run the host ended for memory is run again, whatever it printed before
- [ ] 1.4 Name a branch whose step had no verdict apart from the red ones in `ops/lib/ship.ex` and `ops/lib/land.ex`, with `coding-loop/FR-256/S6` in `ops/test/land_test.exs`. {tokens: 15000} {tier: standard}
  Verify: `cd ops && MIX_DEPS_PATH="$PWD/../deps" mix test test/land_test.exs` is green.
  Fault-injection: ops/lib/ship.ex -- a lost step is named red
  Caught-by: ops/test/land_test.exs -- ship: a step that ended with no verdict is no red of the branch
  Fault-injection: ops/lib/land.ex -- a lost gate asks for a fix
  Caught-by: ops/test/land_test.exs -- a gate that ended with no verdict asks for the same command, not for a fix
