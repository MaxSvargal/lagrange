## Why

Since `charge-and-refund-through-the-paying-provider` (2026-11-28) the
AmeriaBank provider refuses a price in fractions of a dram only when the
order's currency is exactly `"AMD"`
(`lagrange@8bc8bb85e2:packages/lagrange_payments/lib/lagrange_payments/providers/ameriabank.ex:151-156`).
A generated shop spells its currency `"amd"`, so a fractional price is
sent to the bank, which rounds or rejects it after the visitor left the
shop. Axonn's generated-app test
`design/FR-433/S10` is red on the pin of Lagrange 367b34022a.

## What Changes

- The whole-dram refusal compares the order's currency after
  `Money.normalize/1`, and an order with no currency counts as dram, the
  provider's default.

## Consumers

- Every generated shop that takes payments through AmeriaBank.

## Impact

`packages/payment_providers/lib/payment_providers/providers/ameriabank.ex`
and its test.
