## 1. Boundary step

- [ ] 1.1 Write `testing/FR-1054/S1` and `S2` first in `ops/test/boundary_packages_test.exs`; S1 is red on `main`, where every module is recompiled. Then check D1's premise on the fixture and implement the branch it selects. Verify S1, S2 and the step's existing tests. Oracle: on the whole tree, the step's findings with the change equal its findings with `--force`, recorded before the edit; dropping `--force` without the premise check passes S1 only if Boundary reports from its manifest, which S1 asserts by counting recompiled modules and the reported call together.
- [ ] 1.2 Measure `mix gatehouse.step boundary.packages` on the whole tree with a current build, at a 1-minute load under 10. Target: at or under 30 s, from 199.9 s inside `mix precommit --all`. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate check-boundaries-without-recompiling-every-package --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
