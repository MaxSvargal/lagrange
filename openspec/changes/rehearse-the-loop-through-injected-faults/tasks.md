## 1. The fault rehearsal

- [ ] 1.1 Write `coding-loop/FR-888/S1` to `S3` first in `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs` (a scripted agent, a scripted clock and load reader, a scratch upstream it moves and renames); all are red on the base, which has no `--faults`. Then add `packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex`, the scratch host with the watch in `packages/lagrange_loop/lib/lagrange/loop/rehearsal.ex` and `--faults` in `packages/lagrange_loop/lib/mix/tasks/lagrange.loop.ex` (design D1 to D3). Verify the new file passes. Oracle: a pass check that reads only task states, not acts and open items, passes S2 and fails it. {tokens: 60000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- open items addressed to the orchestrator not read in the pass check
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-888/S2 a fault that needs a hand step is red"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- a recovery judged by its end, not by its bound
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-888/S3 a recovery past its bound is red"

## 2. Nightly

- [ ] 2.1 Write `coding-loop/FR-889/S1` first in `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs`; red on the base. Then run `rehearse --faults` after the nightly step of the unit that proves main whole (`packages/lagrange_host`) and open the person item on red. Verify the file passes. Oracle: an item keyed by night, not by fault, opens twice in S1. {after: 1.1} {tokens: 20000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/faults.ex -- the item keyed by the date
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_test.exs -- "coding-loop/FR-889/S1 a red night opens one item"

## 3. Exit proposal

- [ ] 3.1 Write `coding-loop/FR-895/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_exit_test.exs` (a scripted store of 14 nights, scripted vitals, the person item through the loop's item API); all are red on the base, which has no exit reading. Then add the criterion reader in `packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex` over `Vitals` and the nightly records, and call it from the nightly step of `packages/lagrange_host` (design D5, D6). Verify the new file passes. Oracle: a reader that counts 14 nights but not the hand acts passes S1 and fails S2; an item keyed by the night opens twice in S1; a reader that disables the job itself fails S1. {after: 2.1} {tokens: 25000} {tier: standard}
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex -- hand acts not read in the window
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_exit_test.exs -- "coding-loop/FR-895/S2 a break in the window opens no item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex -- the item keyed by the night
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_exit_test.exs -- "coding-loop/FR-895/S1 14 green days open one item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex -- the reader ignores a `!` figure
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_exit_test.exs -- "coding-loop/FR-895/S3 a missed target opens no item"
  Fault-injection: packages/lagrange_loop/lib/lagrange/loop/rehearsal/exit.ex -- a declined item reopens the next night
  Caught-by: packages/lagrange_loop/test/lagrange/loop/fault_rehearsal_exit_test.exs -- "coding-loop/FR-895/S4 a declined item does not reopen at once"

## 4. Gates

- [ ] 4.1 Run the lane gate on the check host, `mix gatehouse.openspec.check` and `openspec validate rehearse-the-loop-through-injected-faults --strict`. Verify each exits 0. {after: 3.1} {no-behavior: gate runs; no logic} {tokens: 8000} {tier: standard}
- [ ] 4.2 After a week of nights, record each fault's recovery minutes in `docs/agents/measurements.md` as MEASURED against the proposal's baseline. {after: 4.1} {no-behavior: a measurement} {tokens: 5000} {tier: standard}
