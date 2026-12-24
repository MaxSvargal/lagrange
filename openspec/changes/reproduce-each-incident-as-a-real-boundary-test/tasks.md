## 1. The rule (`testing/FR-1617`)

- [ ] 1.1 Write `testing/FR-1617/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse/open_spec/real_boundary_rule_test.exs` over a fixture change tree with fixture test files; S1 and S2 are red on the base, which reads no `## Incident`. Then add the check to `Gatehouse.OpenSpec.TaskLedger` (design D1), keep `real_boundary` tests in `Gatehouse.Tests.Lanes` selections (design D3), and add the tag's row to `docs/agents/testing.md`. {tokens: 45000} {tier: standard}
  Fault-injection plan: packages/gatehouse_openspec/lib/gatehouse/open_spec/task_ledger.ex -- accept the tag without reading the file's stand-in lines; S2 fails.
  Fault-injection plan: packages/gatehouse/lib/gatehouse/tests/lanes.ex -- let the tag filter drop `real_boundary` files; S3's selection fails.
  Verify: `cd packages/gatehouse_openspec && mix test test/gatehouse/open_spec/real_boundary_rule_test.exs` green on the 178 lane gate.

## 2. The warm golden test (`testing/FR-1618`)

- [ ] 2.1 After the warm seed fix of lgslotwarm-1129 is on main, or by that change's owner, write `testing/FR-1618/S1` and `S2` in `packages/lagrange_loop/test/lagrange/loop/warm_real_mix_test.exs` with real `mix` (design D4) and the golden file. On `8878b5c55` S1 is red: `Warm.fill/4` keeps `c` only. No library change in this task: it is the oracle of the fix. {after: 1.1} {tokens: 35000} {tier: standard}
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- keep only the apps named by a `deps/` directory (the code of `8878b5c55`); S1 fails.
  Fault-injection plan: packages/lagrange_loop/lib/lagrange/loop/warm.ex -- copy the apps without their `.mix` manifests; S2 fails on a `Compiling` line.
  Verify: `cd packages/lagrange_loop && mix test test/lagrange/loop/warm_real_mix_test.exs` green on the 178 lane gate, and red with each fault.

## 3. Gates and the probe

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix openspec.check`, `mix gatehouse.openspec.ids`, `openspec validate reproduce-each-incident-as-a-real-boundary-test --strict` and the 178 lane gate's precommit and `affected`. Verify each exits 0. {after: 2.1} {tokens: 10000} {tier: standard}
- [ ] 3.2 {probe} {no-behavior: a measurement} After landing, run the probe of the proposal's `## Metric` on the loops host and write the `Probe-result:` note here. Verify: dated after the newest commit of this change, `exit 0`. {after: 3.1} {tokens: 3000} {tier: standard}
