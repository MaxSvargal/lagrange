# Changelog

## Unreleased

- First version: lines priced by their sources and order totals.
- Holds: the `Source` behaviour with `Stock`, `Hold`, `Seat` and
  `Unlimited`, the `SourceCase` contract suite, `State.next/2`, a memory
  store and an Ecto store (`OrderCore.Migration`). An unpaid order is
  released after 30 minutes; a late payment takes its holds again or is
  refunded once.
- Promo codes (`OrderCore.Promo`): a window, a minimum, the lines a code
  names, total and per-buyer limits, one code per order. A use is held at
  placement, counted at payment and given back on release; a code that
  does not apply leaves the order at full price with its reason.
- Payment modes: in full, by a deposit (a fixed amount or a percentage,
  never above the total) with the rest recorded at `fulfil/2`, or on
  receipt, which confirms the order with its lines held.
- Fulfilment: the `OrderCore.Fulfilment` behaviour and its kinds; signed
  download links (`Fulfilment.Download`) valid 7 days and 5 uses, renewable
  from the order, refused once the order is refunded (`OrderCore.refund/2`).
- Recurring plans (`OrderCore.Recurring`): a plan line's subscription
  renewed by charging the saved method each period, past due for 3 days
  after a failed renewal with retries on days 1 and 3, then ended; a
  cancel keeps access to the end of the paid period.
