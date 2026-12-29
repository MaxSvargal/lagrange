## 1. Seat

- [x] 1.1 Write `deployment/FR-482/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_detach_test.exs`, with the stubs of `loop_host_lane_gate_hangup_test.exs` and a `systemd-run` that returns at once without `--wait`; both are red on the base, where `--detach` is refused as a usage error. Then add `--detach` to `lagrange-lane-gate`: the run directory, the self-start in a unit of its own, the detached entry that is its own client and keeps its log and exit in the run directory. Oracle: a detached entry that still watches its SSH session is stopped in S2 with exit 129. {tokens: 60000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_detach_test.exs test/loop_host_lane_gate_hangup_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- the detached entry watching its SSH session (`client_here` without the detached return) ends S2 with exit 129.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_detach_test.exs -- `deployment/FR-482/S2`.
- [x] 1.2 After 1.1, write `deployment/FR-483/S1` and `S2` first in the same file; red on the base, where `attach` and `status` are not gates. Then add `attach ID` and `status ID` and the 7-day removal. Oracle: an attach that copies only the bytes written after it started misses `first` in S1. {tokens: 40000}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_lane_gate_detach_test.exs` green.
  Fault-injection: not run; the oracle above stands as the planned one.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- attach copies only the bytes written after it started
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_detach_test.exs -- "an attach prints the state, the log from its start and the end state, and exits as the run"

## 2. Workstation

- [x] 2.1 Write `testing/FR-1446/S1` to `S3` first in `packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs`, with a stub `ssh` on the scoped `PATH`; red on the base, where `mix gatehouse.remote` does not exist. Then add the task and `Gatehouse.HeavyRun.Remote.start/4`, `follow/3` and the verdict record. Oracle: recording on every state line, `running` included, records a `failed` row in S3. {tokens: 50000}
  Verify: `cd packages/gatehouse && mix test test/mix/tasks/gatehouse_remote_test.exs test/gatehouse/lane_gate_keepalive_test.exs` green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- settling every state line, `running` read as a failure, before the lost-connection branch records a row in S3.
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs -- `testing/FR-1446/S3`.

## 3. Close

- [x] 3.1 Run `openspec validate detach-a-remote-gate-run-and-attach-by-id --strict` and `mix openspec.check`. {tokens: 5000}
  Verify: both green.
  Verified: strict validation, mix openspec.check, 19 remote client tests and all four host scenarios. On macOS the host fixtures used a temporary flock(2) wrapper.
  Fault-injection: packages/lagrange_host/test/loop_host_lane_gate_detach_test.exs -- requiring the exit line immediately after the last tool line rejected a real seat usage summary.
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_detach_test.exs -- deployment/FR-483/S1 failed on the seat peak line and passed with the optional summary.
