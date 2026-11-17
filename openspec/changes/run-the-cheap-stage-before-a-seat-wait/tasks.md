## 1. The early stage (`testing/FR-1318`)

- [ ] 1.1 After `stop-a-prepush-at-its-first-cheap-red` 2.1, write `testing/FR-1318/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gates_cheap_before_seat_test.exs` with stub steps and a held host seat; S1 red on the base, where the run waits for the seat. Then run the cheap steps whose prerequisites all lie in the stage from `Gatehouse.Gates.main/3` before `Gatehouse.HeavyRun.hold/3`, end the run on a cheap red with the summary of `testing/FR-1308`, and run no early stage under `--all` or `GATEHOUSE_CHEAP_STOP=0` (design D1 to D3). Verify S1 to S4, `gates_cheap_stop_test.exs` and `heavy_run_test.exs`. Oracle: running every cheap step early, including one that needs `compile`, fails S3. {tokens: 50000}

## 2. Skip what passed (`testing/FR-1319`)

- [ ] 2.1 After 1.1, write `testing/FR-1319/S1` and `S2` first in the same file, over a seat that frees after a delay; S1 red when the seat run restarts the passed steps. Then record the early passes in the ledger and content key store `run_with_ledger/3` reads (design D4). Verify S1, S2 and `gates_test.exs`. Oracle: recording a pass under the step name alone, not its tree key, fails S2. {tokens: 25000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1 reaches dev1, record for one week each prepush that ended in a cheap red and its seat wait; oracle: 0 s of seat wait for each; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-the-cheap-stage-before-a-seat-wait --strict`. Verify each exits 0. {tokens: 15000}
