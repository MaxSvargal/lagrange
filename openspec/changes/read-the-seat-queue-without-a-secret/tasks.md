## 1. The command (`deployment/FR-12271`)

- [x] 1.1 Leave the refusal of each waiting run beside its queue entry (`deployment/FR-12271/S1`). {tokens: 8000} {tier: standard}
  Verify: `packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- an attached run leaves no refusal in its ticket
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs -- "the seat queue names the holder and why each waiting run was refused"
- [x] 1.2 Name the resource of each refusal (`deployment/FR-12271/S2`). {tokens: 8000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- a promise reads as a shortage of memory
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs -- "each refusal is named by its resource"
- [x] 1.3 Read the queue from any account and change nothing (`deployment/FR-12271/S3`). {tokens: 8000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- `queue` removes a dead run's entry
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_ticket_test.exs -- "an account with no settings reads the queue and changes nothing"

## 2. The check-in (`coding-loop/FR-12421`)

- [x] 2.1 Add the section `seats` (`coding-loop/FR-12421/S1`). {tokens: 8000} {tier: standard}
  Verify: `packages/lagrange_loop/test/lagrange/loop/checkin_tick_test.exs` green.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/checkin_sources.ex -- the section is always empty
  Caught-by: packages/lagrange_loop/test/lagrange/loop/checkin_tick_test.exs -- "a check-in lists the seat queue of each mirror's repository"
- [x] 2.2 Say when the queue does not read (`coding-loop/FR-12421/S2`). {tokens: 5000} {tier: standard}
  Verify: as 2.1.
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/checkin_sources.ex -- the failed read is dropped
  Caught-by: packages/lagrange_loop/test/lagrange/loop/checkin_tick_test.exs -- "a seat queue that does not read is one line, a repository with no seats none"
