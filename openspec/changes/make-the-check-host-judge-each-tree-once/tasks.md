## 1. Main prove (`deployment/FR-1678`)

- [ ] 1.1 Write `deployment/FR-1678/S1` and `S2` in `packages/lagrange_host/test/loop_host_lane_gate_test.exs`, then the prove mark, the wait loop and the superseded end in `lagrange-lane-gate`. {tokens: 40000}
  Verify: the 178 lane gate `step:affected` on the lane tip runs the file green.
  Fault-injection: keep the light-seat rule for a main prove (caught by S1); never compare the main tip in the wait loop (caught by S2); let other claims ignore the mark (caught by S1).
  Caught-by: `deployment/FR-1678/S1`, `deployment/FR-1678/S2`.

## 2. Rerun time (`deployment/FR-1679`)

- [ ] 2.1 Write `deployment/FR-1679/S1` in `packages/gatehouse/test/gatehouse/tests/lanes_alone_test.exs`, then `reruns_until/1`, the `reruns_until:` option and the lane gate's `GATEHOUSE_RERUNS_UNTIL`. {tokens: 30000}
  Verify: the 178 lane gate `step:affected` runs the file green.
  Fault-injection: ignore the time (caught by S1, the test runs 4 times); reclassify a late lane as passes alone (caught by S1, the lane passes warned).
  Caught-by: `deployment/FR-1679/S1`.

## 3. Kept green verdicts (`deployment/FR-1680`)

- [ ] 3.1 Write `deployment/FR-1680/S1` and `S2`, then the verdict record and its answer in `lagrange-lane-gate`. {tokens: 30000}
  Verify: the 178 lane gate `step:affected` runs the file green.
  Fault-injection: leave the main tip out of the key (caught by S1); keep red verdicts (caught by S2).
  Caught-by: `deployment/FR-1680/S1`, `deployment/FR-1680/S2`.

## 4. Warm seat (`deployment/FR-1681`)

- [ ] 4.1 Write `deployment/FR-1681/S1`, then the base-first seat pass in `lagrange-lane-gate`. {tokens: 15000}
  Verify: the 178 lane gate `step:affected` runs the file green.
  Fault-injection: take the first free seat always (caught by S1).
  Caught-by: `deployment/FR-1681/S1`.

## 5. Gates

- [ ] 5.1 {no-behavior: gate runs; no logic} Run `mix gatehouse.openspec.ids`, `mix openspec.check`, `openspec validate make-the-check-host-judge-each-tree-once --strict` and the 178 `step:affected` gate. Verify each exits 0. {tokens: 10000}
