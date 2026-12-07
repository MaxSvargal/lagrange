# OrderCore

One order for anything a shop sells: goods from stock, bookings, seats,
digital goods and plans. Every line is priced by its source, never by the
buyer, and held while the buyer pays. Amounts are integers in the
currency's minor unit, through `PaymentProviders.Money`.

```elixir
{:order_core, "~> 0.1"}
```

## Totals

`OrderCore.Price.total/2` adds the line subtotals, takes off one promo
code, then adds delivery. A percentage rounds half up once per order and a
total is never below zero.

## Orders and holds

```elixir
store = OrderCore.Store.Ecto.new(MyApp.Repo)
:ok = OrderCore.Sources.Stock.put(store, "candle", %{amount: 900, currency: "USD", title: "Candle", count: 3})
{:ok, order} = OrderCore.place(store, [%{source: OrderCore.Sources.Stock, ref: "candle", quantity: 1}])
{:ok, order} = OrderCore.start_payment(store, order.id)
```

Placing an order holds every line in one transaction, or nothing. A
source (`Stock`, `Hold` for bookings, `Seat` for a capacity, `Unlimited`)
implements `OrderCore.Source` and passes `OrderCore.SourceCase`. An order
not paid within 30 minutes is released by `OrderCore.release_due/2`; a
payment fetched paid afterwards takes the holds again, or the order stays
released and a refund is started once (`OrderCore.payment_fetched/4`).
The states are one table, `OrderCore.State`.

## Payment modes

`place/3` takes `pay: :full` (the default), `{:deposit, {:percent, 30}}`,
`{:deposit, {:amount, 500}}` or `:on_receipt`. A deposit is never above
the total; a deposit-paid order records the rest as received when
`OrderCore.fulfil/2` runs. An order paid on receipt is `confirmed` at once
and holds its lines until it is fulfilled or cancelled.

## Promo codes

```elixir
:ok = OrderCore.Promo.put(store, %{code: "SPRING", kind: :percent, value: 10, max_uses: 100, per_buyer: 1})
{:ok, order} = OrderCore.place(store, lines, promo: "spring", buyer: "ann@example.com")
```

A code is matched case-insensitively and checked against its window
(`starts_at`, `ends_at`), `min_subtotal`, `applies_to`, `max_uses` and
`per_buyer`. Its use is held when the order is placed, counted when it is
paid and given back when it is released, so the last use is spent once.
A code that does not apply never stops the order: it is placed at full
price with `{:promo, code, reason}` in its `notes`.

The Ecto store keeps one table; create it from a migration with
`OrderCore.Migration.up/0`. Its tests run when `ORDER_CORE_DATABASE_URL`
names a PostgreSQL database they may drop and create.
