## Context

The data case sets up the sandbox per test: a lazy owner holds one
connection in a transaction and stops at the test's end, rolling back
(`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:157-163`, `lazy_owner.ex:13-28`, `testing/FR-061`). Tests of
one ExUnit module run one at a time, so a module can keep one connection for
all its tests if each test's writes are undone. Postgres savepoints inside
the sandbox transaction do that. `Fixtures.once/2` (`testing/FR-1100`,
approved `make-tests-fast-by-construction`) is the module-fixture shape a
product already uses.

## Goals / Non-Goals

Goal: a module pays for its world once and each test still starts from the
same rows. Non-goal: worlds across modules, or committing worlds.

## Decisions

### D1. `world/2` beside `once/2`

`world(name, repo: repo, build: fun)` in `setup_all` starts a sandbox owner
for the module (`Ecto.Adapters.SQL.Sandbox.start_owner!/2`, not shared),
runs `build` with the `setup_all` process allowed on it, and returns
`{:ok, [{name, value}, {:lagrange_world, %{repo: repo, owner: pid}}]}`. The
owner stops in an `on_exit` of `setup_all`, after the last test, which rolls
the world back.

Rejected: a `world:` option on the data case's `use`. The world's builder is
module code, and `setup_all` already has the place and the order (after the
shares claim of `packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:35`).

### D2. Savepoint per test

When the test context holds `:lagrange_world`, the data case's per-test setup
does not start a lazy owner. It allows the test process on the world owner,
runs `SAVEPOINT lagrange_world` on that connection, and in `on_exit` runs
`ROLLBACK TO SAVEPOINT lagrange_world` through the owner. Processes the test
starts reach the connection through `$callers`, as with any allowance. A test
that leaves the transaction aborted is rolled back the same way, since a
rollback to a savepoint clears the aborted state.

### D3. Refusals

`world/2` raises at `setup_all` when the module's tags hold `:committing` or
`:real_schemas`, naming the tag: those modes need their own connection
outside the sandbox (`packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:143-155`). Shared mode is never used, so
the rule of approved `prevent-flaky-tests-at-the-platform` against a shared
sandbox in an async module (`testing/FR-911/S4`) still holds.

## Evidence

- `packages/lagrange_test_kit/lib/lagrange_test_kit/fixtures.ex:18-41`:
  `once/2` builds in `setup_all` with no connection and is read-only by
  contract.
- `packages/lagrange_test_kit/lib/lagrange_test_kit/data_case.ex:35`,
  `:43-53`, `:157-163`: the module level claims shares only; the sandbox is
  per test.
- `packages/lagrange_test_kit/lib/lagrange_test_kit/lazy_owner.ex:13-28`:
  the owner's transaction begins on checkout and rolls back on checkin.
- RESHER `222-build-test-actors-once-per-module`, design.md: MEASURED
  2026-11-23 on 130.17.17.61 (load about 70 on 16 cores): `tenant!/1`
  24.6 ms and 8 queries, `user!` with groups 274.1 ms and 86 queries; the
  three tenant isolation files 124.2 s, 89.8 s and 47.7 s by the Gatehouse
  durations, and 167.5 s for `extensions/tenant_isolation_test.exs` alone.
  RESHER's own savepoint use: `test/support/liveness.ex` (change 194), with
  `sandbox_subtransaction: false`.

## Risks / Trade-offs

- A test that commits through another connection escapes the rollback. Such
  modules are tagged `:committing` and refused (D3).
- A test that relies on an empty table sees the world's rows. The module
  chooses `world/2`; the doc says the world is the starting state.
