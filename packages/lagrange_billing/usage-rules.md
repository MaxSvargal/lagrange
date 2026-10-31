# lagrange_billing usage rules

Plans, subscriptions, credit packs and the payment provider boundary, as a
`Lagrange.Extension` on `lagrange_kernel`.

- Register `Lagrange.Billing.Extension` in the product declaration; it
  contributes the billing domain, its migrations, the `:billing_events` queue,
  its boot checks and the provider's notification route at
  `/billing/webhooks/:source`, which `lagrange_routes/1` mounts. Configure it under `config :lagrange_billing`, not
  `config :lagrange_platform`.
- The provider is the product's `LagrangePayments.Provider` module, named in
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
