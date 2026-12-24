## 1. The halt report (target: the holder of a binary ceiling halt is named in its report)

- [x] 1.1 Write `verification/FR-1584/S1` first in `packages/gatehouse/test/gatehouse/ceiling_binary_test.exs`, starting a child VM in the way of the existing `verification/FR-1179` tests. S1 is red on the base, which has no `held binary:` line. Then add design D1 to `Gatehouse.Ceiling`. Oracle: ranking by `Process.info(pid, :memory)` names `:holder` with 1 MB. {tokens: 25000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/ceiling.ex -- count each binary's size once per VM, not per process; the share line reads 0% for `:holder`.

## 2. The lane line (target: train requeues on a VM-ceiling halt 0)

- [x] 2.1 Write `verification/FR-1585/S1` and `S2` first in `packages/gatehouse/test/gatehouse/lanes_ceiling_report_test.exs` with fixture lane logs, then add design D2 to `report_side_by_side/3`. Oracle: a report that reads the ceiling from `GATEHOUSE_VM_CEILING` and not from the log prints the wrong C when the child VM had its own ceiling. {tokens: 20000}
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- name every 137 a ceiling halt; S2 fails.
- [ ] 2.2 {needs: orchestrator} Hand the line format of `verification/FR-1585` to the owner of the train queue bridge, so its `red_class` and `harness_fault` count `FAILED (vm ceiling` as `real`; record the reply in design.md. {after: 2.1} {no-behavior: a hand-off to a bridge outside the repository} {tokens: 2000} {tier: standard}

## 3. Gates

- [ ] 3.1 Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate count-a-vm-ceiling-halt-as-the-trees-red --strict` and one 178 lane gate. Verify each exits 0. {after: 2.1} {no-behavior: gate runs} {tokens: 8000} {tier: standard}
