## 1. A waiting run keeps its place and its record

- [x] 1.1 Write `deployment/FR-534/S4` and the attach whose client is gone first in `packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs`, then count the bound of a queued run from the last ask in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate`. {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_lane_gate_queue_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- an ask no longer resets the clock of a queued run
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs -- a run a client waits on or sends again keeps its place past the bound
- [x] 1.2 Write `deployment/FR-12314/S1` and `S2` first in the same test file and `S3` in `packages/lagrange_host/test/lane_run_test.exs`, then read the queue to its end, end a faulted entry with 75 and take an exit 1 without a seat as no answer in `packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run`. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test --include local_play test/loop_host_lane_gate_queue_test.exs test/lane_run_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the reader of the queue stops at the first match again
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_queue_test.exs -- a queue longer than a pipe holds is read to its end
- [x] 1.3 Write `testing/FR-12290/S1` and `S2` first in `packages/lagrange_host/test/lane_run_test.exs`, then open the client's memory to the group and keep an own one where it is closed. {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_host && MIX_DEPS_PATH="$PWD/../../deps" mix test test/lane_run_test.exs` is green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-run -- the memory directory is no longer opened to the group
  Caught-by: packages/lagrange_host/test/lane_run_test.exs -- the memory of a run is open to the group whatever the umask
