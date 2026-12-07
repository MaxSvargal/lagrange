## 0. Order

- [ ] 0.1 Wait for `slim-lagrange-payments-onto-the-open-provider-package` and Axonn's `share-the-payment-clients-as-an-open-library`: `order_core` depends on `payment_providers`. {tokens: 2000}
  Done: `order_core` takes `payment_providers` by `path:` (`PAYMENT_PROVIDERS_PATH` override) from `~/Documents/Projects/payment_providers`; both changes are implemented on the `lane/payments` branches, and their landing is pending (the Lagrange slim needs a person commit). Not ticked: the slim and the Axonn change have not landed.

## 1. The package

- [ ] 1.1 Create the `order_core` repository (MIT, docs, changelog) with `Money` from `payment_providers`. Write `billing/FR-1961/S1` and `S2` first in `test/order_core/price_test.exs` (S2 as a property), then add `OrderCore.Line`, `OrderCore.Price.total/2` (design D3). {tokens: 50000}
  Fault-injection: lib/order_core/price.ex -- the percentage rounded per line instead of once
  Caught-by: test/order_core/price_test.exs -- "billing/FR-1961/S2: totals add up"
  Done: `~/Documents/Projects/order_core` (MIT, README, CHANGELOG, no remote) at `35003ce`; `price_test` FR-1961 S1 and S2 (property) red first, then green. Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.
- [ ] 1.2 Write `billing/FR-1962/S1` to `S4` first in `test/order_core/holds_test.exs`, then add the `Source` behaviour, `Stock`, `Hold`, `Seat`, `Unlimited`, `OrderCore.SourceCase`, `OrderCore.State.next/2` (design D1, D2) and the Ecto store. {tokens: 80000}
  Fault-injection: lib/order_core/sources/stock.ex -- the count read before the lock is taken
  Caught-by: test/order_core/holds_test.exs -- "billing/FR-1962/S1: the last item is sold once"
  Fault-injection: lib/order_core/state.ex -- a paid fetch for a released order moves it to paid
  Caught-by: test/order_core/holds_test.exs -- "billing/FR-1962/S3: a late payment is refunded"
  Done: `order_core@51c8009`: sources `Stock`, `Hold`, `Seat`, `Unlimited`, `SourceCase`, `State.next/2`, memory and Ecto stores; `holds_test` FR-1962 S1-S4 green, the Ecto store's tests green on PostgreSQL (`ORDER_CORE_DATABASE_URL`). Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.
- [ ] 1.3 Write `billing/FR-1963/S1` and `S2` first in `test/order_core/promo_test.exs`, then add `OrderCore.Promo` with held and counted uses. {tokens: 40000}
  Fault-injection: lib/order_core/promo.ex -- the use counted at placement and never released
  Caught-by: test/order_core/promo_test.exs -- "billing/FR-1963/S1: the last use is spent once"
  Done: `order_core@d7bfe94`: `OrderCore.Promo`, a use held at placement, counted at payment, released on release; a refused code leaves the order at full price with `{:promo, code, reason}` in `notes`; per-buyer by the `:buyer` option. `promo_test` FR-1963 S1/S2 green. Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.
- [ ] 1.4 Write `billing/FR-1964/S1` and `S2` first in `test/order_core/payment_modes_test.exs`, then add deposits and payment on receipt. {tokens: 30000}
  Fault-injection: lib/order_core/price.ex -- a deposit allowed above the total
  Caught-by: test/order_core/payment_modes_test.exs -- "billing/FR-1964/S1: a booking takes a deposit"
  Done: `order_core@b4b7f29`: `pay: :full | {:deposit, spec} | :on_receipt`; a fixed deposit above the total is capped at the total, not refused. `payment_modes_test` FR-1964 S1/S2 green. The deposit rule lives in `price.ex`, so the fault went there. Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.
- [ ] 1.5 Write `billing/FR-1965/S1` and `S2` first in `test/order_core/download_test.exs`, then add the `Fulfilment` behaviour and signed download links (design D4). {tokens: 30000}
  Fault-injection: lib/order_core/fulfilment/download.ex -- the use count not checked
  Caught-by: test/order_core/download_test.exs -- "billing/FR-1965/S1: the sixth download is refused"
  Done: `order_core@d787ef3`: `OrderCore.Fulfilment` (kinds `pickup`, `delivery`, `download`, `booking`, `access`, `none`), `Fulfilment.Download` signed with `Plug.Crypto` (7 days, 5 uses, `:days`/`:uses` in the line's opts), `renew/3`, `OrderCore.refund/2`. `download_test` FR-1965 S1/S2 red first, then green. Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.
- [ ] 1.6 Write `billing/FR-1966/S1` and `S2` first in `test/order_core/recurring_test.exs`, then add plan lines and access over `Renewal` and `Period` (design D5). {tokens: 60000}
  Fault-injection: lib/order_core/recurring.ex -- a cancel ends access at once
  Caught-by: test/order_core/recurring_test.exs -- "billing/FR-1966/S2: cancelling keeps the paid period"
  Done: `order_core@3d95d4b`: `OrderCore.Recurring` (`subscribe/5`, `renew_due/3`, `access/3`, `cancel/3`) over `PaymentProviders.Renewal.step/3` and `Period.shift/3`; 3-day grace with retries on days 1 and 3 is the core's own, apart from `Renewal.retry_at/3`. `recurring_test` FR-1966 S1/S2 red first, then green; the full suite passes (27 with PostgreSQL). Offering only `recurring?` providers stays with `platform/FR-363` (2.1). Not ticked: the task ledger takes `Fault-injection:` and `Caught-by:` paths only inside this tree, and `order_core` is its own repository; the orchestrator ticks it by a person commit or moves the notes.

## 2. Lagrange billing

- [ ] 2.1 Write `billing/FR-1967/S1` first in `packages/lagrange_billing/test/lagrange/billing/promo_codes_test.exs`, then take `order_core` in `lagrange_billing` and apply promo codes to plans and credit packs. {tokens: 50000}
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex -- the pack's price sent without the adjustment
  Caught-by: packages/lagrange_billing/test/lagrange/billing/promo_codes_test.exs -- "billing/FR-1967/S1: a code on a credit pack"
  Waits for offer-payments-and-sign-in-as-connections: taking `order_core` in `lagrange_billing` needs `Lagrange.Integrations` and `platform/FR-363`.
