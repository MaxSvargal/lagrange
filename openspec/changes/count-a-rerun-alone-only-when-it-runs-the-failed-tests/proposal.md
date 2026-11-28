## Why

The gate says "passes alone N times, failed under load" when the rerun alone exits 0. It never checks that the rerun ran
the tests that failed. On a RESHER suite generated at one `use` line (`ResherTest.Kit`) every generated test reports
the same `file:LINE`, so the rerun of that line selected none of the six failing tests, exited 0, and the gate passed
the commit as a load flake. Six real failures hid behind the verdict for days (MEASURED 2026-11-28,
`~/lanes/rsflaky154-1128.md`, gate runs 2 and 3: run 2 printed the old verdict for
the isolation and the mechanisms suites of RESHER, each at its one `use` line; run 3, with one line per generated test,
printed six "fails alone" tests, each failing on rerun 1 of 3).

- The failed tests are read from the log as `file:LINE` locations
  (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:957` to `:965`).
- The rerun is `mix test --only location:FILE:LINE FILE`
  (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1259` to `:1261`); ExUnit exits 0 when the filter
  selects no test.
- `passes?` counts the exit status only (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1185` to `:1194`),
  the loop reruns up to `reruns` times and ends in `:passes`
  (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1201` to `:1203`), and the verdict line names the
  location only (`lagrange@705650d01:packages/gatehouse/lib/gatehouse/tests/lanes.ex:1223` and `:1224`).

Searched first (`flaky`, `quarantine`, `rerun`, `alone`, `verdict` over open drafts on origin/main,
`lane/lgdrafts-1128` and `lane/hookdrafts4-1128`; `lane/lgriskdrafts2-1128` is not on the mirror): no open draft
covers it. The approved `rerun-failed-tests-in-one-boot` (`testing/FR-1471` to `FR-1473`) says a test that fails
alone stays red but not what counts as a rerun, and `keep-one-flake-ledger-and-owned-quarantines` records a pass on
rerun as a flake without checking what the rerun ran. This draft is a follow-up of both.

## What Changes

- **`testing/FR-1612`: a rerun alone counts only when it ran the failed tests.** The rerun's output is read for the
  tests it ran. It counts as a pass only when it ran every failed test by name, or the same number of tests with the
  same names, and exited 0.
- **`testing/FR-1613`: a rerun that ran none or other tests is red, not flaky.** The verdict is "not rerun", the lane
  stays failed, and the verdict line names the tests rerun and the tests that did not.

## Non-Goals

- Changing which failures qualify for a rerun, the number of reruns, or how a real "passes alone" is recorded.
- Changing the RESHER kit's line numbers. The kit gives each generated test its own line in RESHER, which is its own
  fix.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: adds `testing/FR-1612` and `testing/FR-1613`.

## Impact

- `gatehouse`: `Gatehouse.Tests.Lanes` (the rerun and its verdict line), `Gatehouse.Tests.Flake` (a "not rerun" is
  not recorded as a pass on rerun).

## Consumers

- `packages/gatehouse/lib/gatehouse/tests/lanes.ex`, every lane rerun of a gate in Lagrange, RESHER, Axonn and
  Reelsberry. Cost: a rerun that ran the failed tests is unchanged; a rerun that ran none turns a green gate red once,
  which is the failure it hid. Escape hatch: `GATEHOUSE_RERUN_CHECK=0` keeps today's exit-status verdict.
- The flake ledger of `keep-one-flake-ledger-and-owned-quarantines`, which reads the verdict. Cost: no entry for a
  "not rerun" test, so a rate counts real passes on rerun only. Escape hatch: the same variable.
