## 1. CPU per step (`testing/FR-1377`)

- [ ] 1.1 Write `testing/FR-1377/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_cpu_test.exs`; red with no `cpu_s`. Then send the tree sum from `Watch` to the starting step, read the VM's CPU and the step's reductions in `Gatehouse.Gates.counted/3`, and write `cpu_s` from `Gatehouse.Catches.step_data/3`, omitted when unmeasured (design D1 to D3). Verify S1 and S2. Oracle: a `cpu_s` from the BEAM delta alone reads under 1 in S1; a step's wall seconds written as `cpu_s` reads 3 in S2. {tokens: 35000}

## 2. Prove

- [ ] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate record-each-gate-steps-cpu-time --strict`. Verify each exits 0. {tokens: 10000}
