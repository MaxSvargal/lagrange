Prepared before approval on branch `draft/record-the-verdict-of-a-routed-gate-run`: task 1.1 is done and its fault injections ran; it is ticked once the contract is approved.

## 1. The verdict of a routed run

- [x] 1.1 Record a green whole gate's verdict on the sent tree in `Remote.run/2` and the attached `Remote.start/4` through one helper; add `test/gatehouse/remote_routed_verdict_test.exs`. Verify: `mix test packages/gatehouse/test/gatehouse/remote_routed_verdict_test.exs packages/gatehouse/test/mix/tasks/gatehouse_remote_test.exs`. Oracle: `testing/FR-1487/S1` and `S2` pass and the `testing/FR-1446` scenarios still pass. {tokens: 15000} {tier: standard}
  Fault-injection: packages/gatehouse/lib/gatehouse/heavy_run/remote.ex -- the `Gatehouse.Verdicts.record/2` call removed from the helper; and the `gate in ["precommit", "prepush"]` guard removed
  Caught-by: packages/gatehouse/test/gatehouse/remote_routed_verdict_test.exs -- FR-1487/S1 failed twice (no `ok` row for the prepush or the precommit); FR-1487/S2 failed on the `step:sobelow` run's row

## 2. Adoption

- [x] 2.1 Products raise the pin; the loop host takes the loop's Lagrange version on its next converge. Verify: a heavy-queue prepush routed to check-178 from the RESHER staging worktree. Oracle: `verdicts.jsonl` gains an `ok` row for the tree with `"seat":"check-178"` and the watch lifts its staging hold without a local prepush. {tokens: 5000} {no-behavior: moved to verify-finished-changes-on-their-hosts}
