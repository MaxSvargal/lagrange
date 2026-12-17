# Tasks

Implementation and local test evidence are recorded below. The checkboxes
track formal acceptance after approval of the proposed contract.

## 1. Machine admission

- [ ] 1.1 Reuse scoped waiters for machine lanes and retain concurrent grants on unrelated ports. Verify testing/FR-9180/S1, the existing cross-VM limit and holder death tests. Keep the test state under the fixture's tmp directory. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- compiled try_slot/3 with eligible = ports, discarding the earlier request
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- the next lane cannot retake a port ahead of a slower waiter
- [ ] 1.2 Check current capacity at the head and protect the full span below reserve. Verify testing/FR-9180/S2 and testing/FR-9180/S4 with a pinned count, missing and high load, and a busy higher port. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- restricted the reserve check to the initial plan while port two was occupied
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- a busy higher port still counts below the reserve
- [ ] 1.3 Separate machine waiters from running children on both the progress line and the board. Verify testing/FR-9180/S3 and retain the local reservation. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- the original status counted all locally held lanes as running
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- the board counts machine waits separately from running lanes

- [ ] 1.4 Confirm the measured peak limits extra ports and the wait event reports actual time. Verify testing/FR-9180/S5. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run.ex -- the original slot ignored measured cost and took only three arguments
  Caught-by: packages/gatehouse/test/gatehouse/machine_slots_memory_test.exs -- a measured peak limits recovery and the wait is recorded once

## 2. Evidence

- [ ] 2.1 {no-behavior: measurement and documentation} Record the two-VM ordering experiment and operator guidance. Verify the Gatehouse Seat suite and focused Gatehouse tests. 12 and 80 passed respectively. {tier: mechanical}

## 3. Detached precommit

- [ ] 3.3 Verify testing/FR-9181/S4 and testing/FR-9181/S5. Confirm snapshot isolation, shared admission and acknowledgement of an existing green result. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the original cache hit returned without acknowledging the job
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs -- only the gate can acknowledge a reusable verdict for its job
- [ ] 3.4 Verify testing/FR-9181/S6 in the loop snapshot suite and rerun the async runner tests. {tier: deep}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/task_gate.ex -- sent a second job while the same id was pending
  Caught-by: packages/lagrange_loop/test/lagrange/loop/task_gate_snapshot_test.exs -- submitting the same task twice delivers one verdict and still permits a retry

- [ ] 3.1 Submit or join a precommit for this worktree, and collect its exit independently of the log. Verify testing/FR-9181/S1 and testing/FR-9181/S3, including a wait with timeout zero and an invalid result. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/quiet/precommit.ex -- returned 0 instead of 75 for a pending or malformed result
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs -- lost or incomplete worker results give no pass
- [ ] 3.2 Match the submitted tree and job when recording and collecting a green verdict. Verify testing/FR-9181/S2 and the existing verdict and input digest tests. {tier: deep}
  Fault-injection: packages/gatehouse/lib/gatehouse/quiet/precommit.ex -- removed the job match from verify/2 so a previous green verdict could pass
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_quiet_test.exs -- a pass belongs to the submitted tree and this job
