# LagrangePayments

Orders and subscription charges for a Lagrange application, on the open
`payment_providers` package.
A payment counts only once its provider confirms it: a signed notification
or the shopper's return page names the payment, and the payment fetched
from the provider decides. Confirming one already paid changes nothing.

```bash
mix igniter.install lagrange_payments
```

`payment_providers` holds the provider clients and everything a version
bump fixes: `PaymentProviders.Provider`, `PaymentProviders.Providers.*`
(Stripe, YooKassa, AmeriaBank, Tochka Bank and a fake),
`PaymentProviders.Notification`, `PaymentProviders.Renewal`,
`PaymentProviders.Webhook`, `PaymentProviders.Money` and the
`PaymentProviders.Fake` test plug. Its own README and usage rules cover
them.

This package keeps what is Lagrange's: the installer, which writes what the
application owns (the `Order` resource, the checkout, the confirmation
page, the webhook route, the owner's orders page and their tests), and
`LagrangePayments.RemoteIp`, the client address behind trusted proxies.

## The old names

Every moved module keeps a `LagrangePayments.*` alias that delegates to
`PaymentProviders.*` and warns at compile time, naming the replacement.
The aliases are removed after 2027-03-01; call `PaymentProviders.*`
before then.

## Configuration

```elixir
config :payment_providers,
  secret_key: System.get_env("STRIPE_SECRET_KEY"),
  webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")

# config/test.exs
config :payment_providers, req_options: [plug: PaymentProviders.Fake]

# forwarded addresses believed from these CIDRs
config :lagrange_payments, trusted_proxies: ["10.0.0.0/8"]
```

Keys that lived under `config :lagrange_payments` move to
`config :payment_providers`, except `trusted_proxies`.
