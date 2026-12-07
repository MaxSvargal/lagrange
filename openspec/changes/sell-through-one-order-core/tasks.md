## 0. Order

- [ ] 0.1 Wait for `slim-lagrange-payments-onto-the-open-provider-package` and Axonn's `share-the-payment-clients-as-an-open-library`: `order_core` depends on `payment_providers`. {tokens: 2000}

## 1. The package

- [ ] 1.1 Create the `order_core` repository (MIT, docs, changelog) with `Money` from `payment_providers`. Write `billing/FR-1961/S1` and `S2` first in `test/order_core/price_test.exs` (S2 as a property), then add `OrderCore.Line`, `OrderCore.Price.total/2` (design D3). {tokens: 50000}
  Fault-injection: lib/order_core/price.ex -- the percentage rounded per line instead of once
  Caught-by: test/order_core/price_test.exs -- "billing/FR-1961/S2: totals add up"
- [ ] 1.2 Write `billing/FR-1962/S1` to `S4` first in `test/order_core/holds_test.exs`, then add the `Source` behaviour, `Stock`, `Hold`, `Seat`, `Unlimited`, `OrderCore.SourceCase`, `OrderCore.State.next/2` (design D1, D2) and the Ecto store. {tokens: 80000}
  Fault-injection: lib/order_core/sources/stock.ex -- the count read before the lock is taken
  Caught-by: test/order_core/holds_test.exs -- "billing/FR-1962/S1: the last item is sold once"
  Fault-injection: lib/order_core/state.ex -- a paid fetch for a released order moves it to paid
  Caught-by: test/order_core/holds_test.exs -- "billing/FR-1962/S3: a late payment is refunded"
- [ ] 1.3 Write `billing/FR-1963/S1` and `S2` first in `test/order_core/promo_test.exs`, then add `OrderCore.Promo` with held and counted uses. {tokens: 40000}
  Fault-injection: lib/order_core/promo.ex -- the use counted at placement and never released
  Caught-by: test/order_core/promo_test.exs -- "billing/FR-1963/S1: the last use is spent once"
- [ ] 1.4 Write `billing/FR-1964/S1` and `S2` first in `test/order_core/payment_modes_test.exs`, then add deposits and payment on receipt. {tokens: 30000}
  Fault-injection: lib/order_core/state.ex -- a deposit allowed above the total
  Caught-by: test/order_core/payment_modes_test.exs -- "billing/FR-1964/S1: a booking takes a deposit"
- [ ] 1.5 Write `billing/FR-1965/S1` and `S2` first in `test/order_core/download_test.exs`, then add the `Fulfilment` behaviour and signed download links (design D4). {tokens: 30000}
  Fault-injection: lib/order_core/fulfilment/download.ex -- the use count not checked
  Caught-by: test/order_core/download_test.exs -- "billing/FR-1965/S1: the sixth download is refused"
- [ ] 1.6 Write `billing/FR-1966/S1` and `S2` first in `test/order_core/recurring_test.exs`, then add plan lines and access over `Renewal` and `Period` (design D5). {tokens: 60000}
  Fault-injection: lib/order_core/recurring.ex -- a cancel ends access at once
  Caught-by: test/order_core/recurring_test.exs -- "billing/FR-1966/S2: cancelling keeps the paid period"

## 2. Lagrange billing

- [ ] 2.1 Write `billing/FR-1967/S1` first in `packages/lagrange_billing/test/lagrange/billing/promo_codes_test.exs`, then take `order_core` in `lagrange_billing` and apply promo codes to plans and credit packs. {tokens: 50000}
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/credit_packs.ex -- the pack's price sent without the adjustment
  Caught-by: packages/lagrange_billing/test/lagrange/billing/promo_codes_test.exs -- "billing/FR-1967/S1: a code on a credit pack"
