## 1. Boundary step

- [x] 1.1 Write `testing/FR-1054/S1` and `S2` first in `ops/test/boundary_packages_test.exs`; S1 is red on `main`, where every module is recompiled. Then check D1's premise on the fixture and implement the branch it selects. Verify S1, S2 and the step's existing tests. Oracle: on the whole tree, the step's findings with the change equal its findings with `--force`, recorded before the edit; dropping `--force` without the premise check passes S1 only if Boundary reports from its manifest, which S1 asserts by counting recompiled modules and the reported call together.
  Premise held (design D1): Boundary 0.12.0 reports from its stored references. S1 counts recompiles by beam modification times.
  Fault-injection: ops/lib/gates/runs.ex -- `force(root, project)` in the compile arguments replaced by `["--force"]`
  Caught-by: ops/test/boundary_packages_test.exs:114 -- a violation in an unchanged module is reported without recompiling the package
  Fault-injection: ops/lib/gates/runs.ex -- `force/2`'s `else: ["--force"]` changed to `else: []`
  Caught-by: ops/test/boundary_packages_test.exs:125 -- with no build, or no stored references, the step compiles and reports the same call
- [x] 1.2 Measure `mix gatehouse.step boundary.packages` on the whole tree with a current build, at a 1-minute load under 10. Target: at or under 30 s, from 199.9 s inside `mix precommit --all`. Record it with `MEASURED <date>` and the load in the design.
  {no-behavior: measurement only}
  Measured at load 53 to 59, not under 10: median 235.40 s forced, 72.65 s after (design, Measurements); the target is not judged at that load.

## 2. Gates

- [ ] 2.1 Run `mix precommit`, `mix gatehouse.openspec.ids` and `openspec validate check-boundaries-without-recompiling-every-package --strict`. Verify each exits 0.
  {no-behavior: gate runs; no logic}
  `mix precommit` and the validation exit 0. `mix gatehouse.openspec.ids` exits 1 on `testing/FR-1050` and `FR-1051`, claimed by `scan-the-repository-once-per-gate-run` and `schedule-the-debt-before-its-dates`; this change claims neither.
