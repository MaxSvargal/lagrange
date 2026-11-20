## Why

`mix gatehouse.handback` fails lanes that never touch three gatehouse
tests, because `package_repeat` (the hand-back's local seed repeat) runs the
whole package suite and these tests fail under it and pass alone with the
same seed:

- `Gatehouse.GatesBesideTest` "S1 the steps the suites do not read run while
  the suites run" (seed 41973)
- `packages/gatehouse/test/gatehouse/first_red_test.exs:77` (seed 742233)
- `packages/gatehouse/test/gatehouse/tests/live_admission_test.exs:91`
  (seed 41973)

Each one asserts on a fixed wall-clock window (5 s, 1 s, 250 ms) for work that
needs several process hops, and the host runs lanes side by side at a load
average far above its core count. MEASURED 2026-11-15 (this lane, 14 cores,
42 busy-loop processes, load average 68 at start): `GatesBesideTest` S1
failed on the first run with `assert_receive {:started, "package_repeat", _}`
after 5000 ms, with the three earlier steps already ended in the mailbox; the
same test passed 10 of 10 on an idle machine.

No open change owns these tests. `name-the-load-flakes-and-fix-them-at-their-causes`
fixes other named files with the same method and does not name them;
`attribute-repeat-failures-to-the-base` only attributes such a failure to the
base and explicitly does not fix any flaky test.

## What Changes

- **A test waits on the state it proves, not on a clock**
  (`testing/FR-1294`). The three tests stop asserting inside fixed windows;
  each waits on its own state predicate (a message, an event, a count) under a
  ceiling that only ends a hung run, and keeps its negative checks as
  quiescence checks that a slow machine cannot turn red.
- No production code changes. The fixes are in the three test files.

## Non-Goals

- Fixing other flaky tests; `name-the-load-flakes-and-fix-them-at-their-causes`
  owns that list.
- Changing `package_repeat`, `mix gatehouse.handback` or the flake ledger.
- Raising a timeout and calling it fixed: a longer fixed window moves the
  failure, it does not remove it (design D1).
- Weakening an assertion. Every assertion stays; only when it is checked
  changes.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1294`.

## Impact

- `gatehouse` tests only: `test/gatehouse/gates_beside_test.exs`,
  `test/gatehouse/first_red_test.exs`,
  `test/gatehouse/tests/live_admission_test.exs`.

## Metric

- Hand-backs red only because of these three tests: at least 3 since
  2026-11-14 (per the orchestrator's report); target 0.
- Failures of the three tests in `mix gatehouse.flake PATH --repeat 20
  --load 2`: target 0 of 20 for each file (MEASURED at landing).

## Assumptions

- Root causes of `first_red_test.exs:77` and `live_admission_test.exs:91` are
  read from the code and not yet reproduced (5 loaded runs of both passed on
  2026-11-15); task 1.1 and 1.2 reproduce each first with `mix gatehouse.flake`
  and confirm or refute the cause by a fault injection before the fix.
