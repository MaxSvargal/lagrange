# Billing and metering

## Money moves only at the payments provider

- The provider is the product's declared `payments` module
  (`PaymentProviders.Provider`), switched on by its credentials. With none,
  billing is off: every tenant keeps its plan and nothing is charged.
  Treat `{:error, :billing_disabled}` as a normal answer.
- The platform owns the subscription: status, plan, period and the saved
  payment method. Start, renew, change and cancel it through
  `Lagrange.Billing.Subscriptions`; never write the row yourself.
- Wrap a provider credential in `Lagrange.Billing.Secret`.
- Change, cancel or credit with the `request_subscription_plan_change`,
  `request_subscription_cancel` and `request_subscription_credit` actions.
  They run at once, audited, and only on a subscription the platform owns.

## A second provider is one module

Implement `PaymentProviders.Provider`: hosted checkout that saves a method,
verified payment notifications, an off-session charge of the saved method,
reading a payment, and refund. Pass every charge's idempotency key to the
provider.

## The ledger is append-only and survives offboarding

- Record consumption with `Lagrange.Metering.enqueue_unit/1`, or
  `Lagrange.Metering.enqueue_units/1` for one call's units in one insert.
  Neither raises; a unit that cannot be enqueued becomes an accounting gap.
- A unit is keyed by `source` and `source_event_id`. A re-report of the
  same key is absorbed, so report again rather than guess whether a write
  landed.
- Record what you could not measure with `Lagrange.Metering.record_gap/1`.
  Never record a zero for an unknown quantity.
- `tenant_ref`, `project_ref` and `run_ref` are opaque strings so a record
  outlives what it names. Offboarding de-identifies records; it never
  deletes them.
- De-identify a tenant id in telemetry with
  `Lagrange.Metering.deidentified_ref/1`, never with your own hash.
- Count only in a meter the product declares.
