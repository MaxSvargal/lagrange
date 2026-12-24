## 1. The pass skips what it cannot read (`coding-loop/FR-1965`)

- [ ] 1.1 Write `coding-loop/FR-1965/S1` first in `packages/lagrange_loop/test/lagrange/loop/waste_test.exs`: a transcript path that cannot be read is named on stderr and the readable one is recorded; red on the base, which raises. Then change `Lagrange.Loop.Waste.scan/3` in `packages/lagrange_loop/lib/lagrange/loop/waste.ex`. Fault-injection plan: read with `File.stream!` again (caught by S1, the pass raises). {tokens: 20000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/waste_test.exs` green (run on 178).
- [ ] 1.2 Write `coding-loop/FR-1965/S2` first in `packages/lagrange_loop/test/lagrange/loop/health_pass_test.exs`: the finding of a failed system unit carries the last line from `lasterr-system.txt`, another unit's does not. Then change `packages/lagrange_loop/lib/lagrange/loop/health_pass/units.ex`. Fault-injection plan: append the line to every unit (caught by the other unit's refute). {tokens: 15000} {tier: standard}
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/health_pass_test.exs` green (run on 178).

## 2. The log file (`deployment/FR-1931`)

- [ ] 2.1 Write `deployment/FR-1931/S1` and `S2` first in `packages/lagrange_host/test/loop_host_waste_test.exs` and `packages/lagrange_host/test/loop_host_health_test.exs`. Then change the loop_host role: the waste service, its log directory, the health service's `LAGRANGE_UNIT_LOGS` and `lagrange-health-units`. Fault-injection plan: read the log of a unit that did not fail (caught by S2's second pair); drop `UMask` (caught by S1). {tokens: 25000} {tier: standard}
  Verify: `cd packages/lagrange_host && mix test test/loop_host_waste_test.exs test/loop_host_health_test.exs` green (run on 178).

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 6000} {tier: standard}
