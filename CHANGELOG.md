# Changelog

## Unreleased

- First version: lines priced by their sources and order totals.
- Holds: the `Source` behaviour with `Stock`, `Hold`, `Seat` and
  `Unlimited`, the `SourceCase` contract suite, `State.next/2`, a memory
  store and an Ecto store (`OrderCore.Migration`). An unpaid order is
  released after 30 minutes; a late payment takes its holds again or is
  refunded once.
