## 1. Order by failure rate (`testing/FR-1217`)

- [ ] 1.1 Write `testing/FR-1217/S1` to `S3` first in `packages/gatehouse/test/gatehouse/gates_order_test.exs` over a fixture step history; red while ready steps start in list order. Then record each step's status and seconds in `gatehouse/steps.jsonl` beside `verdicts.jsonl` (`packages/gatehouse/lib/gatehouse/verdicts.ex`) and order the steps that wait for a slot in `Gatehouse.Gates` by design D1. Verify S1 to S3 and the existing `gates_beside_test.exs`. Fault-injection: order by duration alone; S1 fails. Caught-by: `gates_order_test.exs`. {tokens: 60000}
- [ ] 1.2 {no-behavior: measurement} Replay the last 50 recorded runs of `mix prepush` in list order and in the new order on the loop host; oracle: the mean time to the first failure falls, recorded as `MEASURED <date>` in `docs/measurements/2026.md`. {tokens: 15000}

## 2. One pack (`testing/FR-1218`)

- [ ] 2.1 Write `testing/FR-1218/S1` to `S3` first in `packages/gatehouse/test/gatehouse/tests/pack_test.exs`; red while each lane directory is packed on its own. Then pack the run's files together over the host's slots and split a file by the per-test times (`Gatehouse.Tests.Affected`, `Gatehouse.Tests.Lanes`) by design D2. Verify S1 to S3 and `affected_test.exs`. Fault-injection: split a file that has `setup_all`; S3 fails. Caught-by: `pack_test.exs`. {tokens: 80000}
- [ ] 2.2 {no-behavior: measurement} Compare the longest worker's actual time before and after on a full `mix prepush`; oracle: the gap between the longest and the mean worker falls; `MEASURED <date>`. {tokens: 15000}

## 3. Admission by budget (`testing/FR-1219`)

- [ ] 3.1 Write `testing/FR-1219/S1` to `S4` first in `packages/gatehouse/test/gatehouse/admission_test.exs` over a fake machine of 16 GiB; red while admission counts slots. Then add the ledger to `Gatehouse.HeavyRun`, `Gatehouse.GateSlot` and the lane slots, sized by `Gatehouse.Budget.cost/1` (design D3). Verify S1 to S4 and the existing `gate_slot_test.exs` and `heavy_run_test.exs`. Fault-injection: admit by job count; S1 fails. Caught-by: `admission_test.exs`. {tokens: 90000}
- [ ] 3.2 Make `Lagrange.Loop` sessions take a lease from the same ledger. Verify with a fake ledger that a session waits when the budget is full. {tokens: 40000}
- [ ] 3.3 {no-behavior: measurement} Run nine lanes at once on the owner's Mac as on 2026-11-10 and record resident memory and wall time; oracle: resident memory stays below capacity less the reserve; `MEASURED <date>`. {tokens: 15000}

## 4. Batched landing (`testing/FR-1220`)

- [ ] 4.1 Write `testing/FR-1220/S1` to `S4` first in `packages/lagrange_loop/test/lagrange/loop/land_batch_test.exs` over a fixture repository and a scripted prepush; red while each head is graded alone. Then add the batch, the bisect and the batch size to `Lagrange.Loop.Land` and its queue by design D4. Verify S1 to S4 and `runner_land_push_test.exs`. Fault-injection: land the whole batch when the first half is red; S2 fails. Caught-by: `land_batch_test.exs`. {tokens: 100000}
- [ ] 4.2 {no-behavior: measurement} Land twelve heads from a backlog with and without batching on the loop host; oracle: prepush runs per landed head fall; `MEASURED <date>`. {tokens: 15000}

## 5. Precommit by reach (`testing/FR-1221`)

- [ ] 5.1 Write `testing/FR-1221/S1` to `S4` first in `packages/gatehouse/test/gatehouse/tests/reach_test.exs`; red while precommit runs more than the graph selects. Then select by the compiler manifest joined with `Closure.affected_in/3`, keep `closure: :tree` tests out of the commit gate and print the count (design D5). Verify S1 to S4 and `closure_test.exs`. Fault-injection: drop the closure union; S3 fails. Caught-by: `reach_test.exs`. {tokens: 70000}
- [ ] 5.2 {no-behavior: measurement} Time `mix precommit` on ten recent commits before and after, and check that every failure of the full suite on those commits was also caught by the queue's prepush; `MEASURED <date>`. {tokens: 15000}

## 6. Platform tests once per platform commit (`testing/FR-1222`)

- [ ] 6.1 Read what `test/hooks/hooks_test.sh`, `approve_flow_test.sh`, `write_gaps_test.sh` and `skill_budget_test.sh` assert in a RESHER checkout, and record in design D6 which ones assert platform behaviour; a person or RESHER's lane does this, since this repository's lane may not read it. {no-behavior: a reading; its result edits design.md} {tokens: 10000}
- [ ] 6.2 Write `testing/FR-1222/S1` to `S4` first in `packages/gatehouse/test/gatehouse/platform_row_test.exs`; red with no row reader. Then add the platform row, written by the platform's gates, and `mix gatehouse.platform.check` for a product to run as the thin check (design D6). Verify S1 to S4. Fault-injection: read the latest row whatever the pin; S3 fails. Caught-by: `platform_row_test.exs`. {tokens: 60000}
- [ ] 6.3 Port the qualifying shell tests of 6.1 into the platform's suite. Verify the platform's gates run them and write the row. {tokens: 40000}

## 7. Gates

- [ ] 7.1 Run `mix precommit`, `mix gatehouse.openspec.ids`, `mix openspec.check` and `openspec validate schedule-gate-work-by-measured-cost --strict`. Verify each exits 0. {no-behavior: gate runs; no logic} {tokens: 20000}
