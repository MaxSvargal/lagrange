## 1. Billing confirms and refunds at the paying provider

- [x] 1.1 Write the tests first, in `packages/lagrange_billing/test/lagrange/billing/paying_provider_test.exs`, with two configured fake providers, the second not the release default. Each fake records the calls it gets.
  - A pack bought at the second provider, confirmed through `CreditPacks.confirm/1`, reaches the second provider's `payment/1`.
  - A pack bought at the second provider and refunded runs `RefundCreditPayment` against the second provider.
  - A refund effect row whose payload has no `"provider"` (the shape on `main`) refunds at the default provider.
  - `Subscriptions.credit/3` on a subscription charged at the second provider refunds at the second provider.

  The first, second and fourth are red on `main`; the third is green. Then fix `credit_packs.ex:141`, the payload at `credit_grant.ex:62`, `RefundCreditPayment.run/2` and `subscriptions.ex:945`. Verify the new test, then `cd packages/lagrange_billing && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 50000}
  Fault-injection plan: drop `provider:` from the payload at `credit_grant.ex:62`; the second case fails.
  Fault-injection: dropped `provider:` from the payload; "a refunded pack paid at the second provider is refunded there" failed (3/4 passed).
  Caught-by: `packages/lagrange_billing/test/lagrange/billing/paying_provider_test.exs`.
  Oracle: `git grep -n 'Payments.refund(\|Payments.confirm(' packages/lagrange_billing/lib` shows a provider option on every call; `RefundCreditPayment` passes one whenever the payload names a provider.

## 2. Providers take the money they should

- [x] 2.1 In `packages/lagrange_payments/test/providers/stripe_test.exs`, add a case first: a refund of a `pi_` ref posts `/v1/refunds` with that payment intent and reads no Checkout Session. It is red on `main`. Then make `LagrangePayments.Stripe.refund/3` take a `pi_` ref directly and read the session for a `cs_` ref only. Verify the Stripe tests and `cd packages/lagrange_payments && MIX_DEPS_PATH="$PWD/../../deps" mix test`. {tokens: 25000}
  Fault-injection plan: route a `pi_` ref through `retrieve_session/1` again; the new case fails on the unexpected session request.
  Fault-injection: ran the new case with every ref read as a session (the code on `main`); it failed on the session lookup's 404.
  Caught-by: the new `pi_` refund case in `packages/lagrange_payments/test/providers/stripe_test.exs`.
- [x] 2.2 In `packages/lagrange_payments/test/providers/ameriabank_test.exs`, next to "a price in fractions of a dram is refused" (`:356`), add a case first: a USD order of 1234 minor units is sent to the bank, not refused with `:amount_not_accepted`. It is red on `main`. Then guard `payable/1` (`ameriabank.ex:151`) on the order's currency being AMD. Verify both cases and the AmeriaBank suite. {tokens: 20000}
  Fault-injection plan: drop the currency guard; the USD case is refused with `:amount_not_accepted`.
  Fault-injection: ran the USD case without the guard (the code on `main`); it was refused with `:amount_not_accepted`.
  Caught-by: the new USD case in `ameriabank_test.exs`.
  Oracle: the existing dram case at `:356` stays green unchanged.

## 3. Gates

- [x] 3.1 Run `mix gatehouse.openspec.task_commit charge-and-refund-through-the-paying-provider --ticked` (Bash timeout 600000). Verify it exits 0. {no-behavior: gate runs} {tokens: 15000}
