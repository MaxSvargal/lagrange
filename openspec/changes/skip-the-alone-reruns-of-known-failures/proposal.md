## Why

After every lane of a test step ends, Gatehouse reruns each failed test
alone, three times, one boot after another
(`retry_failures/5` in `packages/gatehouse/lib/gatehouse/tests/lanes.ex`).
A product that keeps a ledger of tests known to fail on `main` already
knows the answer for those tests: they fail, and the ledger judges them
afterwards. On Axonn's 217 check host this phase takes 2474 to 5420 s per
prepush with 12 to 15 of 16 cores idle, and 10 of 13 rerun boots in
pin-1124s were ledgered tests (see `## Evidence`).

## What Changes

- **A known failure is not rerun alone (`testing/FR-1509`).** A lane
  table MAY export `known_failures/1`, given the project root and
  returning the test names its ledger lists. A failed test in that list
  is reported as `known failure` and not rerun; every other failure is
  rerun as today.
- Axonn's table returns the rows of `ops/baselines/main_failures.tsv`
  after the pin that carries this.

## Non-Goals

- Moving the ledger into Gatehouse (`move-the-suite-ledgers-into-gatehouse`).
- Keeping ledgered tests out of the lanes
  (`keep-one-flake-ledger-and-owned-quarantines`).
- How the remaining failures rerun (`rerun-failed-tests-in-one-boot`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1509` (added).

## Impact

- gatehouse: `Gatehouse.Tests.Lanes` (`retry_failures/5` and the optional
  table callback).
- Axonn, after the pin: `Ops.Lanes.known_failures/1`.

## Metric

ESTIMATED: 2000 to 2300 s per Axonn full prepush (10 ledgered tests, one
boot and one Docker publish or browser journey each), 0 s for a product
without the callback. Measured by task 3.1. Falsified if a full Axonn run
with ledgered failures still prints a rerun line for a ledgered test.
