## 1. CPU per step (`testing/FR-1388`)

- [x] 1.1 Write `testing/FR-1388/S1` and `S2` first in `packages/gatehouse/test/gatehouse/step_cpu_test.exs`; red with no `cpu_s`. Then send the tree sum from `Watch` to the starting step, read the VM's CPU and the step's reductions in `Gatehouse.Gates.counted/3`, and write `cpu_s` from `Gatehouse.Catches.step_data/3`, omitted when unmeasured (design D1 to D3). Verify S1 and S2. Oracle: a `cpu_s` from the BEAM delta alone reads under 1 in S1; a step's wall seconds written as `cpu_s` reads 3 in S2. {tokens: 35000}
  Verify: `mix test test/gatehouse/step_cpu_test.exs` red before (no `cpu_s`), 2 passed after.
  Fault-injection: packages/gatehouse/lib/gatehouse/step_cpu.ex -- the OS process reading dropped, `cpu_s` from the BEAM share alone
  Caught-by: packages/gatehouse/test/gatehouse/step_cpu_test.exs:24 -- "a step that starts busy children counts their CPU" (0.01 against at least 5)
  Fault-injection: packages/gatehouse/lib/gatehouse/catches.ex -- `step_data/3` wrote the step's wall seconds as `cpu_s`
  Caught-by: packages/gatehouse/test/gatehouse/step_cpu_test.exs:39 -- "a step that only waits uses almost none" (3.1 against under 0.5)

## 2. Prove

- [x] 2.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix openspec.check` and `openspec validate record-each-gate-steps-cpu-time --strict`. Verify each exits 0. {tokens: 10000}
  Verify: `openspec validate --strict` valid, `mix openspec.check` exit 0, `mix precommit` through the task commit's gate.
