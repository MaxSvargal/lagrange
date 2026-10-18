# Billing and metering

## Money moves only at the provider

- The provider is the product's declared `payments` module, switched on by
  its credentials:

  ```elixir
  config :axonn, Axonn.Billing,
    secret_key: Axonn.Billing.Secret.new(System.fetch_env!("STRIPE_SECRET_KEY")),
    webhook_secret: Axonn.Billing.Secret.new(System.fetch_env!("STRIPE_WEBHOOK_SECRET"))
  ```

  With no key, billing is off: every tenant keeps its plan and nothing is
  reported. Treat `{:error, :billing_disabled}` as a normal answer.
- Wrap a provider credential in `Axonn.Billing.Secret`. Only the provider
  module calls `Axonn.Billing.Secret.reveal/1`.
- Send people to `Axonn.Billing.checkout_url/5` and
  `Axonn.Billing.portal_url/3`. A live subscription answers
  `{:error, :already_subscribed}`.
- Change, cancel or credit with `Axonn.Billing.request_plan_change/4`,
  `request_cancel/3` and `request_credit/4`. The local subscription follows
  the provider's signed event; never write it yourself.

## A second provider is one module

Implement every `Axonn.Billing.Provider` callback. Return events in the
platform's shape (`ref`, `type`, `occurred_at`, `customer_ref`,
`subscription`) with `status` mapped to `trialing`, `active`, `past_due`,
`canceled` or `incomplete`. Pass every write's idempotency key to the
provider.

## The ledger is append-only and survives offboarding

- Record consumption with `Axonn.Metering.enqueue_unit/1`. It never
  raises; a unit that cannot be enqueued becomes an accounting gap.
- A unit is keyed by `source` and `source_event_id`. A re-report of the
  same key is absorbed, so report again rather than guess whether a write
  landed.
- Record what you could not measure with `Axonn.Metering.record_gap/1`.
  Never record a zero for an unknown quantity.
- `tenant_ref`, `project_ref` and `run_ref` are opaque strings so a record
  outlives what it names. Offboarding de-identifies records; it never
  deletes them.
- De-identify a tenant id in telemetry with
  `Axonn.Metering.deidentified_ref/1`, never with your own hash.
- Count only in a meter the product declares.
