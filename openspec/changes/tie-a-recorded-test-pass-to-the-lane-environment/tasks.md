## 1. The fingerprint in the key (`testing/FR-1179`)

- [ ] 1.1 Write `testing/FR-1179/S1` to `S3` first in {tier: standard}
  `packages/gatehouse/test/gatehouse/tests/closure_test.exs` with two
  fixture `sh` executables (one a symlink of the other) on a fixture
  PATH and a recorded pass; red on `main`, where the key ignores the
  env. Run each of the three in both closure modes, under the same
  scenario ids (SCR-001). Then add the `.environment` entry to `Closure.build/2` by
  design D1 and D2. Done when S1 to S3 and the `testing/FR-001`
  scenarios pass in both modes. Oracle: the same fixture test is due under a
  different `sh` and not due under a symlink to the same one.
  Fault-injection: the fingerprint hashes the `sh` name, not its
  resolved file; the entry is added in the module mode only.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/closure_test.exs`.

## 2. The lane's env (`testing/FR-1180`)

- [ ] 2.1 Write `testing/FR-1180/S1` first in {tier: standard}
  `packages/gatehouse/test/gatehouse/tests/affected_test.exs`; red on
  the result of 1.1, where the planner's env is used. Then thread
  `env:` through `keys_in/3`, `Affected.selection/3` and the lanes
  built by `ops/lib/lanes.ex` by design D3. Done when S1 passes and
  `mix gatehouse.affected --dry-run` under bash plans a test whose
  pass was recorded under the dash lane.
  Fault-injection: `selection/3` ignores `env:`.
  Caught-by: `packages/gatehouse/test/gatehouse/tests/affected_test.exs`.

## 3. Close

- [ ] 3.1 Run `mix precommit` and `mix openspec.check`. Done when {tier: standard}
  both are green.
  {no-behavior: a gate run}
