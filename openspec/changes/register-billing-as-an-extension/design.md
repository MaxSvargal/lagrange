## Context

Billing's footprint outside its directory is `platform_config.ex:53`, the
`billing_events` queue, and `:61`, `Billing.crontab()`. Billing names
Metering 7 times and Operators twice. Metering does not name Billing.

## Decisions

- **Billing and payments are one extension.** `lagrange_payments` has no
  children. Billing's webhook route is its only inbound entry.
- **`requires: [:metering]`** is checked at boot (`platform/FR-072/S5`).

## Reuse record

- `Lagrange.Extension` and its folds from `add-the-extension-contract` are
  reused.
- `Billing.crontab/0` is reused as the callback.

## Enforcement

Tests keyed `platform/FR-072/S1` (registered: the queue starts) and `S5`
(billing without metering stops the boot) run against billing.

## Risks / Trade-offs

- **A product that lists `extensions` and forgets billing stops charging.**
  Mitigation: the boot check logs every extension in the default set that
  the declaration leaves out.
