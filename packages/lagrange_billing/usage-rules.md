# lagrange_billing usage rules

Plans, subscriptions, credit packs and the payment provider boundary, as a
`Lagrange.Extension` on `lagrange_kernel`.

- Register `Lagrange.Billing.Extension` in the product declaration; it
  contributes the billing domain, its migrations, the `:billing_events` queue,
  its boot checks and the provider's notification route at
  `/billing/webhooks/:source`, which `lagrange_routes/1` mounts. Configure it under `config :lagrange_billing`, not
  `config :lagrange_platform`.
- The provider is the product's `PaymentProviders.Provider` module, named in
  `config :lagrange_billing, Lagrange.Billing.Payments, provider:`. With no
  credentials billing is off: treat `{:error, :billing_disabled}` as a normal
  answer.
- Start, renew, change and cancel a subscription through
  `Lagrange.Billing.Subscriptions` and the `request_subscription_*` actions.
  Never write a `Lagrange.Billing.Subscription` row yourself.
- Wrap a provider credential in `Lagrange.Billing.Secret`.
- Name the price list with `config :lagrange_billing, :plans_path`, starting
  from `priv/billing/plans.sample.yaml`, and seed it with
  `mix lagrange.billing.seed_plans`.
- Money moves only at the provider, from a declared effect, never inside a
  transaction. Pass every charge's idempotency key to the provider.
- Hold credits before work that spends them with
  `Lagrange.Billing.CreditReservations.reserve/4`, settle each named part once
  with `Lagrange.Billing.CreditReservations.settle/5`, and `Lagrange.Billing.CreditReservations.close/3` the reservation; close returns the rest, and
  `Lagrange.Billing.CreditReservations.release_abandoned/1` (run by `Workers.ReleaseCreditHolds`) frees a hold
  nobody closed. A refused `reserve` holds nothing. Mark the work's
  consumption rows with `credit_reservation_id`; they are not counted again.
  A grant that expired during the hold comes back as a grant with
  `returned_from_id`, spendable for `returned_credit_days` (default 30).
- A paid plan with no price-list row reads zero included credits; run
  `mix lagrange.billing.seed_plans`.
