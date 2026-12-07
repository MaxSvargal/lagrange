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
