## 1. The gate's entry (`deployment/FR-12258`, `deployment/FR-12259`)

- [ ] 1.1 Write `deployment/FR-12258/S1` and `S2` first in `packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs`, then write `admitted/PID` at the heavy run's running line. {tokens: 30000} {tier: standard}
  Verify: that file and `loop_host_lane_gate_cost_admission_test.exs` green.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- call `admit` before the queue wait
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs -- a queued run promises no memory
- [ ] 1.2 Write `deployment/FR-12259/S1` first in the same file, then name both times in `wall_end`. {after: 1.1} {tokens: 15000} {tier: standard}
  Verify: as 1.1.
  Fault-injection: packages/lagrange_host/priv/ansible/roles/loop_host/files/lagrange-lane-gate -- count the wall from the claim
  Caught-by: packages/lagrange_host/test/loop_host_lane_gate_load_wait_test.exs -- a cut run names its wait and its work

## 2. Product first (`coding-loop/FR-12298`)

- [ ] 2.1 Write `coding-loop/FR-12298/S1` and `S2` first in `packages/gatehouse/test/gatehouse/heavy_run/product_first_test.exs`, then order the queue and ask it before each heavy step. {tokens: 40000} {tier: standard}
  Verify: that file green.
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/queue.ex -- order by arrival alone
  Caught-by: packages/gatehouse/test/gatehouse/heavy_run/product_first_test.exs -- a platform step waits for a queued product run

## 3. The hosts

- [ ] 3.1 {needs: person} {no-behavior: a converge} Converge the check hosts and read `admitted/` on 130 while a run queues. Verify it names no queued run. {after: 1.2} {tokens: 3000} {tier: standard}
