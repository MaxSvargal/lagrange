## 1. Overhead in the plan (`testing/FR-1563`)

- [x] 1.1 Write `testing/FR-1563/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/start_overhead_plan_test.exs` (`async: true`, a store fixture with recorded overheads and predicted items); S1 and S2 are red on the base, where the floor is capped at 60 s and `wall_bound/2` counts predictions only. Then add the overhead to each item's planned cost in `Gatehouse.Tests.Lanes` and lift the floor to twice the median in `Gatehouse.Tests.StartOverhead.floor_ms/3` (design D1, D2). Verify S1 to S3 and the existing `start_overhead_test.exs` and `lanes_test.exs`. Fault-injection: keep `min(@most_ms)` after the new floor; S1 must still see four items and fail. Second: add the overhead to the plan but not to `wall_bound/2`; S2 must warn and fail. {tokens: 40000}

## 2. Phases (`testing/FR-1564`)

- [x] 2.1 Write `testing/FR-1564/S1` and `S2` first in `packages/gatehouse/test/gatehouse/tests/start_overhead_phases_test.exs` (`async: true`, lane log fixtures). Then print the four marks from `LagrangeTestKit.start/1` and read them in `Gatehouse.Tests.StartOverhead.finish/2` (design D3). Verify S1, S2 and `start_overhead_test.exs`. Fault-injection: read the marks but drop the database phase; S1's four phases then sum short of the overhead and it must fail. {tokens: 30000}

## 3. Measure

- [ ] 3.1 {no-behavior: measurement} After 2.1 is on main, read the `affected` lines of three train prepush logs: the overhead sum, each phase's sum, the wall time and its bound. Record them with `MEASURED <date>` in `docs/agents/measurements.md` beside design.md, Evidence, and name the largest phase for the follow-up. Verify each train of 25 or more `lagrange_loop` files has an overhead sum of at most 800 s (proposal.md, Metric). {tokens: 10000} {tier: standard}

## 4. Gates

- [ ] 4.1 {no-behavior: gate runs; no logic} Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate count-each-test-items-start-overhead-in-its-plan --strict`. Verify each exits 0. {tokens: 10000} {tier: standard}
