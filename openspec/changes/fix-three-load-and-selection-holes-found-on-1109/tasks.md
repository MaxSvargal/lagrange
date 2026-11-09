## 1. The prepush play flake

- [ ] 1.1 Run `mix gatehouse.flake
  packages/lagrange_host/test/loop_host_prepush_test.exs --repeat 20
  --load 2`; record failures and seeds as `MEASURED <date>`. Find the
  cause of "Could not find play.yml" at line 567 (`FR-258/S3`) and
  confirm it with a fault injection that fails in one run. Fix at the
  cause; no sleep, no wider timeout. Verify 20 of 20 under the same
  command. Oracle: a retry or a longer wait passes the loaded repeat
  and fails the injection.

## 2. The affected selection

- [ ] 2.1 Reproduce the miss with `mix gatehouse.affected --explain`
  for a change `CredentialsTest` depends on, and write the test first:
  the selection includes `CredentialsTest`; red on `main`. Then fix
  the storage cross-package scan. Verify the test green. Oracle: a
  fix that selects every test passes the inclusion assertion and
  fails the existing narrow-selection tests of `affected_test.exs`.

## 3. The ops suites under load

- [ ] 3.1 Run the `ops` suites under `--load 2`, record which tests
  time out, and find what they wait on. Fix that cause. Verify 20 of
  20 under load. Oracle: a raised `@moduletag timeout` passes the
  repeat and is refused by review as a bump.

## 4. Gates

- [ ] 4.1 Run `mix precommit`, `mix openspec.check` and `openspec
  validate fix-three-load-and-selection-holes-found-on-1109
  --strict`. Verify each exits 0. {no-behavior: gate runs; no logic}
