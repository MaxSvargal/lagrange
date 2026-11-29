## Why

A test module whose tests only read a shared set of database rows rebuilds
those rows before every test, because the kit gives a module no database
connection that outlives one test:

- `LagrangeTestKit.Fixtures.once/2` builds a value once per module
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex:23-41`) but
  runs `build:` in `setup_all`, where no sandbox connection exists, and its
  doc says a fixture a test writes to belongs in `setup` (`packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex:18-20`).
- The data case's `setup_all` only claims shares
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:35`); the
  sandbox is per test: each test starts a lazy owner and stops it on exit
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:157-163`, `lazy_owner.ex:13-28`), which rolls back every
  row the module built.

RESHER change `222-build-test-actors-once-per-module`, design.md D3 (request
P1), asks the kit for a module fixture in the sandbox: `setup_all` takes the
owner, builds the world, and each test runs inside a savepoint that is rolled
back after it. RESHER builds a temporary helper for it (222, task 3.1), and
task 3.3 removes that helper once the kit ships this. MEASURED 2026-11-23 in
222's design: the three tenant isolation files of RESHER (162 tests) spend
261.7 s, each test building two companies, a user with groups (274.1 ms, 86
queries per `user!`) and about 15 actions per company.

## What Changes

- `LagrangeTestKit.Fixtures.world/2` (`testing/FR-1506`): called in
  `setup_all` of a module that uses the data case, it checks out one sandbox
  connection for the module, runs `build:` on it and returns the value under
  its name. Each test of the module is allowed on that connection, runs
  inside a savepoint, and the savepoint is rolled back after the test, even
  when the test fails or its transaction errors.
- The module stays async against other modules. A module tagged
  `:committing` or `:real_schemas` that calls `world/2` is refused with the
  reason.

## Non-Goals

- Changing `Fixtures.once/2`, which stays the read-only, no-database fixture.
- Fixtures shared between modules.
- Seeding actors without actions; RESHER does that with the kit's existing
  `LagrangeTestKit.Seed.seed!/2` (222, D1).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `test-kit`: adds `testing/FR-1506`, a module's world on one sandbox
  connection with a savepoint per test.

## Impact

- `packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex`,
  `data_case.ex` (the per-test branch when the context holds a world owner).
- No change for a module that does not call `world/2`.
