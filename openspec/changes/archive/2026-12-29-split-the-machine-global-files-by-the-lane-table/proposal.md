## Why

A product's machine-global files run in serial items, each with its own
database server, and Gatehouse cuts them into at most two items per rank
(`@machine_global 2` in `Gatehouse.Tests.Lanes`). A product whose table
can hold more servers then folds the items itself. Axonn's
`Ops.Lanes.machine_global_lanes/2` deals six items onto four lanes by
index, so the two 1438 s halves of rank 2 join the two rank-0 halves on
lanes 1 and 2, while lanes 3 and 4 get 55 to 127 s. In every complete
Axonn prepush on the 217 check host one of those lanes is the critical
path and runs alone for 2460 to 2700 s with 12 to 14 idle cores (see
`## Evidence`; the cap is in `packages/gatehouse/lib/gatehouse/tests/lanes.ex`).

## What Changes

- **The table says how many machine-global items run at once
  (`testing/FR-1508`).** A lane table MAY export
  `machine_global_partitions/0`. Gatehouse cuts each rank's
  machine-global files by recorded duration into at most that many items
  (two when the table exports none), and starts at most that many
  machine-global items at once, longest first.
- **Products drop their fold.** With the cut and the bound in Gatehouse,
  a product needs no fold of its own; Axonn deletes
  `machine_global_lanes/2` after the pin that carries this change.

## Non-Goals

- How many database servers a host holds: that stays the table's answer
  (Axonn's bound by Docker memory).
- The plain lanes' cut (`testing/FR-1304`) and order (`testing/FR-1243`,
  `testing/FR-1360`).
- Splitting a single long machine-global file: one file stays one item.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `testing`: `testing/FR-1508` (added).

## Impact

- gatehouse: `Gatehouse.Tests.Lanes.affected_lanes/4` (the serial count
  and the at-once bound of machine-global items).
- Axonn, after the pin: `ops/lib/lanes.ex` loses `machine_global_lanes/2`
  and its fold, keeps `machine_global_partitions/0`.

## Metric

ESTIMATED: a 4-way cut of the 3284 s of machine-global work predicts about
830 s per lane against 1548 s folded; expected saving 1700 to 2300 s on
an Axonn full prepush, 0 s on a product with one server. Measured by task
3.1: the machine-global span and the step's wall time on two full Axonn
runs before and after. Falsified if the longest machine-global lane still
exceeds 1.5 times the mean of the others on a full run.
