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

The Ecto store keeps one table; create it from a migration with
`OrderCore.Migration.up/0`. Its tests run when `ORDER_CORE_DATABASE_URL`
names a PostgreSQL database they may drop and create.
