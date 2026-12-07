# order_core usage rules

One order for anything a shop sells: goods from stock, bookings, seats,
downloads and plans, priced by their source and held while the buyer pays.

## Entry points

- `OrderCore.place/3`, `start_payment/2`, `payment_fetched/4`,
  `release_due/2`, `fulfil/2` and `refund/2` move an order through the
  states of `OrderCore.State`.
- `OrderCore.Price.total/2` prices an order: line subtotals, one promo
  code, then delivery.
- A store is `OrderCore.Store.Ecto.new(repo)`, or `OrderCore.Store.Memory`
  in tests.
- A source implements `OrderCore.Source` and passes `OrderCore.SourceCase`;
  a fulfilment kind implements `OrderCore.Fulfilment`.
- `OrderCore.Recurring` subscribes, renews through
  `PaymentProviders.Renewal` and answers access for a plan.

## Rules

- Price a line only through its source; never take a price, a total or a
  discount from the buyer's request.
  (advisory: the price a caller passes is its own; `price_test.exs` pins the totals)
- Amounts are integers in the currency's minor unit, through
  `PaymentProviders.Money`; never floats.
  (advisory: an amount's type is the caller's; the order tests pin the unit)
- An order becomes paid only through `payment_fetched/4` with a payment
  the provider reported `:succeeded`; never mark it paid from a return URL
  or a webhook body.
  (advisory: what a caller writes to its own tables is its own; the holds and payment-mode tests pin the paid path)
- Hand out a download only through `OrderCore.Fulfilment.Download`, whose
  links are signed, counted and expire.
