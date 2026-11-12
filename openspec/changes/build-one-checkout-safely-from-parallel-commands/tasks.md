## 1. The lock

- [ ] 1.1 Write `testing/FR-1229/S1` first in `ops/test/consolidation_lock_test.exs` over a fixture project that copies the root alias; it must fail on the base with `File.Error` under `consolidated/` in at least one of 8 processes. If it does not, record the 20 runs under this task with `MEASURED <date>`, write a spec change request naming the real cause and stop the change. Then hold the lock of design D1 in `keep_consolidated/1`. Verify S1 and the existing `testing/FR-1053` scenarios. Oracle: dropping the lock fails S1.
- [ ] 1.2 Write `testing/FR-1229/S2` first in the same file; red while the lock is a plain file that outlives its holder. Verify S2. Oracle: a lock left behind by a killed holder fails S2 by its wait.

## 2. The rerun

- [ ] 2.1 Write `testing/FR-1230/S1` and `S2` first in `packages/gatehouse/test/gatehouse/build_race_test.exs`; S1 is red on the base, where the step ends failed. Then add the signature and the one rerun of design D2 to the gate runner, and let `Lagrange.Loop.Gate` treat the `environment` end as it treats other environment ends. Verify S1 and S2. Oracle: rerunning without a bound passes S2's fault and fails it.

## 3. Gates

- [ ] 3.1 Run 8 parallel `mix lagrange.loop rehearse` in one checkout three times and record the crash count under this task with `MEASURED <date>`. {no-behavior: a measurement}
- [ ] 3.2 Run `mix precommit`, `mix openspec.check` and `openspec validate build-one-checkout-safely-from-parallel-commands --strict`. Verify that each exits 0. {no-behavior: gate runs; no logic}
