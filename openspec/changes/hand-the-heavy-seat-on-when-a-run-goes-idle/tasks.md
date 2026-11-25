Approved by the operator on 2026-11-25 ("apply all the optimizations", answering the tests-research-1126 findings).

## 1. The guest

- [ ] 1.1 Write `testing/FR-1512/S1` to `S3` first in `packages/gatehouse/test/gatehouse/heavy_run/idle_guest_test.exs` with a seat directory and a fake holder record; S1 red on the base. Then publish the board state with the seat record (design D1) and admit one guest (D2, D3). Verify S1 to S3 and the existing `heavy_run` tests. Oracle: a bound counted on running lanes alone admits a guest beside a holder with waiting lanes and fails S2. {tokens: 45000}

## 2. Measure

- [ ] 2.1 {no-behavior: measurement} After 1.1 reaches the check host, read the queue waits of runs queued behind a full Axonn prepush, before and after. Record them with `MEASURED <date>` in `docs/agents/measurements.md`. {tokens: 10000}

## 3. Gates

- [ ] 3.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix gatehouse.openspec.check` and `openspec validate hand-the-heavy-seat-on-when-a-run-goes-idle --strict`. Verify each exits 0. {tokens: 10000}
