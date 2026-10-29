# lagrange_billing

Plans, subscriptions, credit packs and the payment provider boundary
(`LagrangePayments.Provider`), as a `Lagrange.Extension` on `lagrange_kernel`.
`Lagrange.Billing.Extension` contributes the billing domain, its migrations,
the `:billing_events` queue and its boot checks.

`mix igniter.install lagrange_billing` adds it to a product: the dependency, the
`extensions` entry and its config keys with defaults.

```elixir
# mix.exs
{:lagrange_billing, path: "../../packages/lagrange_billing", env: Mix.env()}
```

```elixir
# config/config.exs
config :lagrange_billing, ash_domains: [Lagrange.Billing]
config :lagrange_billing, Lagrange.Billing.Payments, provider: MyApp.Payments
config :lagrange_billing, Lagrange.Billing.Rates, rates: %{...}

config :lagrange_platform, Lagrange.Tenancy.Tenant,
  period_platform_tokens: Lagrange.Billing.Calculations.PeriodPlatformTokens
```

Keys still set under `:lagrange_platform` are read for one more pin, with a
boot warning per key.
