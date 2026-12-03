## Why

Axonn's draft `share-the-payment-clients-as-an-open-library` (task 0.1,
`axonn@f3157eb6e:openspec/changes/share-the-payment-clients-as-an-open-library/tasks.md:3`)
moves the payment provider clients out of `lagrange_payments` into an
open package, working name `payment_providers`, so the interpreter and
every generated application use the same clients and get a provider fix
by a version bump. Its D1 decides which files go and which stay. The
Lagrange half is this change: slim `lagrange_payments` to what stays,
depend on the package, and keep thin aliases for one deprecation window
so Lagrange and Axonn move in separate commits.

## What Changes

- **`lagrange_payments` keeps only what is the platform's
  (`billing/FR-1955`).** `provider.ex`, `providers/*`, `fake.ex`,
  `fake/checkout.ex`, `http.ex`, `money.ex`, `key.ex`,
  `order_numbers.ex`, `stripe.ex`, `webhook.ex`, `body_reader.ex`,
  `renewal.ex`, `notification.ex`, `period.ex`, `proration.ex`,
  `clock.ex` and `config.ex` leave for the package. `remote_ip.ex`, the
  install task, `priv/item.yaml`, `priv/axonn.yaml` and the templates
  stay. `lagrange_payments` depends on the package. The test-kit hook
  of `config.ex` and the fake provider's clock offset of `clock.ex`
  stay in Lagrange's test kit, as the package's D2 cuts them.
- **Aliases for one window (`billing/FR-1956`).** Each moved public
  module keeps a `LagrangePayments.*` module that delegates to the
  package's and is marked `@deprecated` with the window's end date. A
  compile of a caller names the replacement. After the window a
  follow-up change deletes them.

## Non-Goals

- Creating the package's repository or publishing it to Hex: person
  steps of the Axonn change.
- Renaming anything inside the package beyond the prefix.
- `lagrange_billing`'s own code beyond its alias imports.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `billing`: `billing/FR-1955`, `billing/FR-1956`.

## Consumers

- `lagrange_billing` and `lagrange_hosting` (both list
  `lagrange_payments` in `packages/lagrange_billing/mix.exs` and its twin): keep compiling through the aliases,
  then move to the package's names.
- Axonn: `Axonn.Product`, `Axonn.Studio.Connected`,
  `Axonn.Studio.Payments` and the promoted payment tests move in its
  own commit; `share-the-payment-clients-as-an-open-library` names
  this change.

Cost: one dependency, 17 files removed, alias modules for the window.
Escape hatch: the aliases keep every existing call working through the
window.

## Impact

- `lagrange_payments`: lib shrinks from 23 files (4,012 lines) to
  `lagrange_payments.ex`, `remote_ip.ex`, the install task and the
  aliases; `mix.exs` gains the package.
- `lagrange_test_kit`: takes the config hook and the fake clock offset.

## Evidence

Read on Lagrange 46282fbd4c and Axonn `deploy-axonn-with-the-framework-scripts`, 2026-12-03.

| What | Where |
|---|---|
| Task 0.1 | `axonn@f3157eb6e:openspec/changes/share-the-payment-clients-as-an-open-library/tasks.md:3` |
| What moves and stays (D1), the cuts (D2) | `axonn@f3157eb6e:openspec/changes/share-the-payment-clients-as-an-open-library/design.md:12`, `axonn@f3157eb6e:openspec/changes/share-the-payment-clients-as-an-open-library/design.md:29` |
| 23 files, 4,012 lines | `git ls-files packages/lagrange_payments/lib` |
| Lagrange consumers | `packages/lagrange_billing/mix.exs`, `packages/lagrange_hosting/mix.exs` |
| Catalog item declarations stay | `packages/lagrange_payments/priv/item.yaml`, `packages/lagrange_payments/priv/axonn.yaml` |
