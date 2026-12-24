## 1. The base rerun (`testing/FR-1250`)

- [x] 1.1 Write `testing/FR-1250/S1` to `S3` first in
  `packages/gatehouse/test/gatehouse/tests/repeat_base_test.exs` over a
  two-commit fixture repository with a seed-dependent test; red on
  `main`, where S1 fails the step. Then add the rerun phase to
  `Gatehouse.Tests.Repeat` by design D1 to D3, with the base worktree of
  D2 and `GATEHOUSE_BASE_RERUN`, `_RUNS` and `_DEADLINE`. Verify: the file
  passes, and `repeat_test.exs` and `repeat_pool_test.exs` still pass.
  Oracle: S2 fails when the rerun runs on the lane's tree instead of the
  base sha; S3 fails when a touched file is rerun.
  Verify: `mix test test/gatehouse/tests/repeat_base_test.exs repeat_test.exs repeat_pool_test.exs` in packages/gatehouse: 18 passed; red before the rerun phase (the step raised on the base flake of S1).
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/repeat.ex -- at_base/4 checked out HEAD instead of the base sha
  Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_base_test.exs -- "a test that passes at the base stays the lane's"
  Fault-injection: packages/gatehouse/lib/gatehouse/tests/repeat.ex -- attribute/4 reran every failing file, touched or not
  Caught-by: packages/gatehouse/test/gatehouse/tests/repeat_base_test.exs -- "a failure in a touched file is not rerun"

## 2. The base flake's records (`testing/FR-1251`)

- [ ] 2.1 Write `testing/FR-1251/S1` and `S3` first in the same file, then
  add the `base_rerun` source to `Gatehouse.Tests.Flake.record/3` and open
  the register row through `mix gatehouse.flake.rate --register` by
  design D4. Verify: the file passes, and `flake_events_test.exs` and
  `flake_rate_test.exs` still pass. Oracle: S3 fails when the item is
  keyed by test name instead of test key.
  Done in the 1.1 commit: the `base_rerun` flake event, keyed by test key, one per sighting (`repeat_base_test.exs`, S1 and S3 event halves).
  Blocked: the flake item. `mix gatehouse.flake.rate --register` and the warnings register do not exist on the base (`keep-one-flake-ledger-and-owned-quarantines` 3.2 is blocked on `keep-main-clean-at-each-landing`), so S1's register row and S3's one-row-per-key half are unwritten.
- [x] 2.2 Write `testing/FR-1251/S2` first in
  `packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs`, then
  list base flakes under the hand-back's base findings and keep the
  verdict `ok`. Update the lane protocol skill's base-findings line to
  point at that section. Verify: the test passes. Oracle: S2 fails when
  the verdict reads the step's raw failure count.
  Verify: `mix test test/mix/tasks/gatehouse_handback_test.exs` in packages/gatehouse: 19 passed; the base flake lands as a `base-finding` note and the verdict stays `ok`. The note names the test, the seed and the base sha; the register row is not named, see 2.1.
  Fault-injection: packages/gatehouse/lib/gatehouse/handback.ex -- repeat/4 turned each base flake into a failed step finding
  Caught-by: packages/gatehouse/test/mix/tasks/gatehouse_handback_test.exs -- "a base flake of the repeat is a base finding and the verdict stays ok"

## 3. Close

- [x] 3.1 Run `mix precommit`, `openspec validate
  attribute-repeat-failures-to-the-base --strict`, `mix
  gatehouse.openspec.ids` and `mix gatehouse.openspec.check`. Done when
  all are green.
  {no-behavior: a gate run}
  Verify: `mix precommit` exits 0 (green on base main); `openspec validate attribute-repeat-failures-to-the-base --strict` valid; `mix gatehouse.openspec.ids` prints `id collisions: 0`; `mix gatehouse.openspec.check` ends `openspec: clean`, its listed findings belong to other changes.
- [ ] 3.2 A week after landing, count hand-backs that carry a hand-made {tier: standard}
  base proof for a `package_repeat` failure, and red hand-backs whose only
  failure was a base flake. Record them as MEASURED in
  `docs/agents/measurements.md`. Done when both are recorded against the
  Metric targets.
  {no-behavior: a measurement}
