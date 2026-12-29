## 1. Provider

- [x] 1.1 Write `billing/FR-1957`'s scenarios first in `packages/lagrange_payments/test/providers/tochka_test.exs`, then add `LagrangePayments.Providers.Tochka` with its stub and list it in `LagrangePayments.Provider`. {tokens: 60000}
  Verify: `cd packages/lagrange_payments && mix test test/providers/tochka_test.exs` (8 tests green).
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- APPROVED read as :pending
  Caught-by: packages/payment_providers/test/providers/tochka_test.exs:104 -- "billing/FR-1957/S2: an approved payment reads in kopecks and names its order"
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- every currency taken
  Caught-by: packages/payment_providers/test/providers/tochka_test.exs:114 -- "billing/FR-1957/S3: an order in another currency is refused before any call"
- [x] 1.2 Write `billing/FR-1958`, `billing/FR-1959` and `billing/FR-1960` in the same test, then add the webhook check, refunds and receipts. {tokens: 40000}
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- the RS256 check's answer ignored
  Caught-by: packages/payment_providers/test/providers/tochka_test.exs:154 -- "billing/FR-1958/S2: a webhook signed by another key is unverified"
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- a refund reads succeeded before Tochka lists it
  Caught-by: packages/payment_providers/test/providers/tochka_test.exs:162 -- "billing/FR-1959/S1: a refund sends rubles and succeeds once Tochka lists it"
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- the receipt dropped under a VAT type
  Caught-by: packages/payment_providers/test/providers/tochka_test.exs:174 -- "billing/FR-1960/S1: under a VAT type the start carries a receipt"
- [x] 1.3 A live sandbox check under `mix test.live` (tier `:tochka`). {tokens: 10000}
  Verify: `cd packages/lagrange_payments && mix test --include live test/live/tochka_sandbox_test.exs` (1 test green against the sandbox, 2026-12-04).
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/providers/tochka.ex -- the sandbox base URL pointed at /sandbox/v9
  Caught-by: packages/payment_providers/test/live/tochka_sandbox_test.exs:31 -- "the sandbox starts a payment and reads one back"

## 2. Declarations

- [x] 2.1 Declare Tochka in `priv/axonn.yaml`, the installer, the billing settings, the known hosts and the usage rules. {tokens: 20000}
  Fault-injection: packages/lagrange_payments/lib/mix/tasks/lagrange_payments.install.ex -- TOCHKA_MERCHANT_ID left out of runtime.exs
  Caught-by: packages/lagrange_payments/test/mix/tasks/lagrange_payments_install_test.exs:29 -- the payments golden differs

## 3. Gates

- [x] 3.1 Run the gates for `lagrange_payments`, `lagrange_billing` and `lagrange_hosting`. {tokens: 5000}
  Fault-injection: ops/tiers.exs -- the `:tochka` tier declared with no row in the tier table
  Caught-by: packages/lagrange_test_kit/lib/mix/tasks/lagrange_test_kit.tier_table.ex -- `mix openspec.check` -- "tier table: :tochka -- declared with no row"

## 4. Webhook body

- [x] 4.1 Read a notification body no parser read (Tochka's `text/plain` JWT) in `LagrangePayments.Notification.handle/3`. Verify `billing/FR-1958/S3`.
  Verify: `cd packages/lagrange_payments && mix test test/notification_test.exs`.
  Fault-injection: packages/lagrange_payments/lib/lagrange_payments/notification.ex -- the body defaults to "" when `raw_body` is unset
  Caught-by: packages/payment_providers/test/notification_test.exs:54 -- "billing/FR-1958/S3: a body no parser read, such as text/plain, is read for the provider"
