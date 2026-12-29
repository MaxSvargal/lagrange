## 1. A mirror-only row is probed by its mirror alone (target: 0 clone, unit or skill rows for a `checkout: false` row, from 3)

- [x] 1.1 Write `deployment/FR-566/S1` and `S2` first in `packages/lagrange_host/test/host_probe_loop_items_test.exs` (split by `split-the-last-long-pole-test-files`, SCR-001), using its `setup_host/2` fixture with one more row, `ash_sdui`, with `checkout: false` and no directory. S1 is red on the base, which prints `fail dev1:clone:ash_sdui`. Then filter the row's specs in `LagrangeHost.LoopProbe.account_specs/2` (design D1). Verify S1 and S2. Fault-injection plan: remove the filter, or invert it so a row with no `checkout` key is skipped; S1 must fail with the clone row and S2 must fail with the missing clone row of a checked-out row. {tokens: 20000} {tier: standard}
  The scenarios are in `test/host_probe_loop_units_test.exs`, the file the contract names.
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_probe.ex:136 -- a mirror-only row keeps its clone, skill and unit specs (the base)
  Caught-by: packages/lagrange_host/test/host_probe_loop_units_test.exs:74 -- "a mirror-only row has its mirror row and no other"
  Fault-injection: packages/lagrange_host/lib/lagrange_host/loop_probe.ex:136 -- the filter skips every row whose `checkout` is not true
  Caught-by: packages/lagrange_host/test/host_probe_loop_units_test.exs:88 -- "a checked-out row is still probed in full"
