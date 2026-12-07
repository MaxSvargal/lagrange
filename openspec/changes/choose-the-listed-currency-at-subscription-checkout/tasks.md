## 1. New subscription checkout

- [x] 1.1 Add the server-side listed-currency option to the existing checkout and verify exact pricing, unpriced input, the existing default, retries and subsequent subscription currency with a fake provider. {tokens: 18000}
  Fault-injection: packages/lagrange_billing/lib/lagrange/billing/subscriptions.ex:43 -- ignore opts[:currency] and always price in Billing.currency()
  Caught-by: packages/lagrange_billing/test/lagrange/billing/checkout_test.exs:446 -- "the checkout charges the plan's listed amount and the subscription keeps it" fails
