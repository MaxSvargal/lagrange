## 1. Measure first

- [ ] 1.1 {no-behavior: measurement} On the RESHER tree of the 2026-11-06 diff, time `Gatehouse.Tests.Closure.build/2` and `affected_in/3` for the three modules, and count the picked tests against 279; record `MEASURED <date>` in `docs/measurements/2026.md` and in design.md Context. Oracle: the selection takes seconds, not hours. {tokens: 10000}

## 2. One selection (`verification/FR-1204`, `FR-1205`)

- [ ] 2.1 Write `verification/FR-1204/S1` to `S3` first in `packages/gatehouse_openspec/test/gatehouse_openspec/mutants_check_selection_test.exs` over a fixture repository; red while the step runs `--cover` per file. Then make the moved `mutants.check` select through the mutate runner's graph call and delete its coverage phase (design D1). Verify S1 to S3. Fault-injection: restore a per-file `--cover` call; S1 fails. Caught-by: `mutants_check_selection_test.exs`. {tokens: 30000}
- [ ] 2.2 Write `verification/FR-1205/S1` to `S4` first in the same file; red with no `--narrow`. Then add `--narrow`, the count and the tree cache (design D2). Verify S1 to S4. Fault-injection: key the cache without the tree; S3 fails. Caught-by: `mutants_check_selection_test.exs`. {tokens: 30000}
- [ ] 2.3 {no-behavior: measurement} Run one picked set of 25 files with and without `--narrow` on the RESHER tree; record the crossover count as `MEASURED <date>` and set the default count from it. {tokens: 10000}

## 3. Ceiling and fallback (`verification/FR-1206`, `FR-1207`)

- [ ] 3.1 Write `verification/FR-1206/S1` to `S3` first in the same file; red with no ceiling. Then add `ceiling_ms` and the `unchecked` listing (design D3). Verify S1 to S3. Fault-injection: ignore the ceiling when mutants are queued; S1 fails. Caught-by: `mutants_check_selection_test.exs`. {tokens: 30000}
- [ ] 3.2 Write `verification/FR-1207/S1` to `S4` first in the same file; red while an unplaced file is `uncovered`. Then add the fallback and the `unplaced` outcome (design D4). Verify S1 to S4. Fault-injection: fall back to the whole suite on no match; S3 fails. Caught-by: `mutants_check_selection_test.exs`. {tokens: 30000}

## 4. Prove it on the measured case

- [ ] 4.1 {no-behavior: measurement} After the pin reaches RESHER, run its record step on the 2026-11-06 diff (HEAD 19f87da's change against `develop`); record the wall time and the number of coverage processes (0 expected) as `MEASURED <date>` in `docs/measurements/2026.md`, against 4 h 18 min 44 s and 279. Replace the proposed 20 minute default with a value from this run, with headroom. Done when the run is under the recorded ceiling. {tokens: 10000}
