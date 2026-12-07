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

## Fulfilment and downloads

A line's `kind` (`:pickup`, `:delivery`, `:download`, `:booking`,
`:access` or `:none`) says how it reaches the buyer; each kind is fulfilled
by a module of the `OrderCore.Fulfilment` behaviour.

```elixir
opts = [store: store, secret: secret_key_base]
{:ok, link} = OrderCore.Fulfilment.Download.fulfil(order, line, opts)
{:ok, %{order_id: id, ref: ref}} = OrderCore.Fulfilment.Download.fetch(link, opts)
{:ok, link} = OrderCore.Fulfilment.Download.renew(order.id, ref, opts)
```

A download link is signed with the store's secret and lives 7 days and 5
uses unless the line's `opts` declare `:days` or `:uses`. A link past
either limit is refused with `:expired` or `:used_up`, an altered one with
`:invalid`, and a link of an unpaid or refunded order (`OrderCore.refund/2`)
with `:unpaid` or `:refunded`. `renew/3` gives a paid order's buyer a new
link from the order's page.

## Recurring plans

A line of kind `:plan` with `opts: [interval: :month]` (or `:year`)
starts a subscription once its first payment saved a method at the
provider:

```elixir
{:ok, sub} = OrderCore.Recurring.subscribe(store, order, line, payment.method)
OrderCore.Recurring.renew_due(store, provider, DateTime.utc_now())
OrderCore.Recurring.access(store, sub.id, DateTime.utc_now())
```

`renew_due/3` charges the saved method once per period through
`PaymentProviders.Renewal`, with periods from `PaymentProviders.Period`.
Access is `:active` until the period's end, `:past_due` for 3 days after a
failed renewal (retried on days 1 and 3), then `:ended`. `cancel/3` keeps
access to the end of the paid period and charges nothing more.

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
