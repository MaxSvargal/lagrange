## Context

Billing's footprint outside its directory is `platform_config.ex:53`, the
`billing_events` queue, and `:61`, `Billing.crontab()`. Billing names
Metering 7 times and Operators twice. Metering does not name Billing.

## Decisions

- **Billing and payments are one extension.** `lagrange_payments` has no
  children. Billing's webhook route is its only inbound entry.
- **`requires: [:metering]`** is declared for the record; the kernel always
  provides `:metering`, so the check cannot fail for billing. `FR-072/S5` is
  graded with a fixture extension.
- **An opted-out product answers Stripe with 404.** Stripe retries a non-2xx
  delivery for up to three days, so an event sent to a product that
  registers billing late is processed then. A 200 would drop it.
- **`seed_plans` refuses outside billing.** It returns
  `{:error, {:extension_not_registered, Lagrange.Billing.Extension}}`; seeding
  plans a product never charges against is a configuration mistake to name,
  and nothing is written.

## Reuse record

- `Lagrange.Extension` and its folds from `add-the-extension-contract` are
  reused.
- `Billing.crontab/0` is reused as the callback.

## Enforcement

Tests keyed `platform/FR-072/S1` (registered: the queue starts) and
`platform/FR-077/S1`-`S3` run against billing.

## Risks / Trade-offs

- **A product that lists `extensions` and forgets billing stops charging.**
  Mitigation: the boot check logs every extension in the default set that
  the declaration leaves out.
- **Rollback.** Reverting the pin puts billing back on the kernel lists; no
  stored data changes. Billing jobs queued while billing was unregistered
  run once it is back (`platform/FR-072/S10`).
