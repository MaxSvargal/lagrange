## 1. The fault rehearsal

- [ ] 1.1 Write `coding-loop/FR-888/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs` (a scripted agent, a scripted clock and load reader, a scratch upstream it moves and renames); all are red on the base, which has no `--faults`. Then add `packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex`, the scratch host with the watch in `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex` and `--faults` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (design D1 to D3). Verify the new file passes. Oracle: a pass check that reads only task states, not acts and open items, passes S2 and fails it. {tokens: 60000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- open items addressed to the orchestrator not read in the pass check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-888/S2 a fault that needs a hand step is red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- a recovery judged by its end, not by its bound
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-888/S3 a recovery past its bound is red"

## 2. Nightly

- [ ] 2.1 Write `coding-loop/FR-889/S1` first in `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs`; red on the base. Then run `rehearse --faults` after the nightly step of the unit that proves main whole (`packages/lagrange_host`) and open the person item on red. Verify the file passes. Oracle: an item keyed by night, not by fault, opens twice in S1. {after: 1.1} {tokens: 20000}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- the item keyed by the date
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-889/S1 a red night opens one item"

## 3. Gates

- [ ] 3.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate rehearse-the-loop-through-injected-faults --strict`. Verify each exits 0. {after: 2.1} {no-behavior: gate runs; no logic} {tokens: 8000}
- [ ] 3.2 After a week of nights, record each fault's recovery minutes in `docs/agents/measurements.md` as MEASURED against the proposal's baseline. {after: 3.1} {no-behavior: a measurement} {tokens: 5000}
