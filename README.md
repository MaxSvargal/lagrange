# PaymentProviders

Orders and subscription charges paid through Stripe or YooKassa. A payment
counts only once its provider confirms it: a signed notification or the
shopper's return page names the payment, and the payment fetched from the
provider decides. Confirming one already paid changes nothing.

```bash
mix igniter.install payment_providers
```

The library holds what every application shares and a version bump fixes:

- `PaymentProviders.Provider` and `PaymentProviders.Providers.*`: Stripe,
  YooKassa and a fake for tests and previews.
- `PaymentProviders.Notification`: mark an order paid once its provider says
  it is.
- `PaymentProviders.Renewal`: charge a saved method for a subscription period.
- `PaymentProviders.Webhook`: verify a webhook's signature over its raw body.
- `PaymentProviders.Fake`: Stripe for the application's tests, without the
  network.

The installer writes what the application owns: the `Order` resource, the
checkout, the confirmation page, the webhook route, the owner's orders page
and their tests.

## Configuration

```elixir
config :payment_providers,
  secret_key: System.get_env("STRIPE_SECRET_KEY"),
  webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")

# config/test.exs
config :payment_providers, req_options: [plug: PaymentProviders.Fake]
```
