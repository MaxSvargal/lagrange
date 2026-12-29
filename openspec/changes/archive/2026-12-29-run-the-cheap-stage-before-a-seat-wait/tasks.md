## 1. The early stage (`testing/FR-1318`)

- [x] 1.1 After `stop-a-prepush-at-its-first-cheap-red` 2.1, write `testing/FR-1318/S1` to `S4` first in `packages/gatehouse/test/gatehouse/gates_cheap_before_seat_test.exs` with stub steps and a held host seat; S1 red on the base, where the run waits for the seat. Then run the cheap steps whose prerequisites all lie in the stage from `Gatehouse.Gates.main/3` before `Gatehouse.HeavyRun.hold/3`, end the run on a cheap red with the summary of `testing/FR-1308`, and run no early stage under `--all` or `GATEHOUSE_CHEAP_STOP=0` (design D1 to D3). Verify S1 to S4, `gates_cheap_stop_test.exs` and `heavy_run_test.exs`. Oracle: running every cheap step early, including one that needs `compile`, fails S3. {tokens: 50000}
  Verified: S1 to S3 red on the base (each run waited for the held host seats and ran out, exit 75), S4 green there; then S1 to S4 green with `gates_cheap_stop_test.exs`, `gates_cheap_stage_test.exs` and `heavy_run_test.exs`. The early stage runs only when the run would wait (`Gatehouse.HeavyRun.waits?/0`, which looks at each seat and takes none), so `testing/FR-1308/S5` stays green; SCR-001 asks the owner to confirm that reading of `testing/FR-1318`. The early steps are `Gatehouse.Gates.Cheap.early/2` over the gate's `waits/1`; the run goes through `run_with_ledger/3` with the stage's stop, and a red ends it through the same summary and records as a seat run.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates/cheap.ex -- `Cheap.early/2` returns the whole cheap stage, so `text`, which needs `compile`, runs before the seat.
  Caught-by: packages/gatehouse/test/gatehouse/gates_cheap_before_seat_test.exs -- (S3: `text started ... microseconds before the seat`).

## 2. Skip what passed (`testing/FR-1319`)

- [x] 2.1 After 1.1, write `testing/FR-1319/S1` and `S2` first in the same file, over a seat that frees after a delay; S1 red when the seat run restarts the passed steps. Then record the early passes in the ledger and content key store `run_with_ledger/3` reads (design D4). Verify S1, S2 and `gates_test.exs`. Oracle: recording a pass under the step name alone, not its tree key, fails S2. {tokens: 25000}
  Verified: S1 and S2 green with FR-1318/S1 to S4 and `gates_test.exs` (28 tests). The early stage of 1.1 already runs through `run_with_ledger/3`, so its passes land in `_build/prepush.passed` and the content key store with no new code. The held seats free once the early steps land, so the delay is the early stage itself. In S2, `a.txt` changes while the run waits: `loop.rehearsal` (reads it) runs again, `text` (reads `b.txt`) stays skipped. The two faults below were each put in, run, and reverted.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- the early stage runs through `run/2` with no ledger, so the seat run starts `loop.rehearsal` and `text` again.
  Fault-injection: packages/gatehouse/lib/gatehouse/gates.ex -- separately, a ledger row counts under the step name alone, not its tree.
  Caught-by: packages/gatehouse/test/gatehouse/gates_cheap_before_seat_test.exs -- (FR-1319/S1: `loop.rehearsal started 2 times`; FR-1319/S2: `assert [early, again] = starts_of(run, "loop.rehearsal")`).

## 3. Measure

- [x] 3.1 {no-behavior: measurement} After 2.1 reaches dev1, record for one week each prepush that ended in a cheap red and its seat wait; oracle: 0 s of seat wait for each; `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000} {tier: standard} {no-behavior: moved to verify-finished-changes-on-their-hosts}

## 4. Gates

- [x] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate run-the-cheap-stage-before-a-seat-wait --strict`. Verify each exits 0. {tokens: 15000}
  Verified: each exits 0 on 232edc87f: precommit green, 0 id collisions, `openspec: clean` (it notes the coding-loop and verification specs over the spec byte cap, as on the base), and the change is valid under `--strict`.
