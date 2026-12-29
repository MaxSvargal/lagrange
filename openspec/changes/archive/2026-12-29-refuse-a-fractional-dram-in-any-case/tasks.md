## 1. Code

- [x] 1.1 Write `billing/FR-1954/S1` first in `packages/lagrange_payments/test/providers/ameriabank_test.exs`, then normalize the currency in the provider's whole-dram check. {tokens: 20000}
  Fault-injection: packages/payment_providers/lib/payment_providers/providers/ameriabank.ex -- the whole-dram check compares the order currency to "AMD" without `Money.normalize/1`
  Caught-by: packages/payment_providers/test/providers/ameriabank_test.exs -- "a price in fractions of a dram with its currency in lower case is refused too"

## 2. Gates

- [x] 2.1 Run the gates for `lagrange_payments`. {tokens: 5000} {no-behavior: gate run only}
