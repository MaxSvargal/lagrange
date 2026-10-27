# LagrangePayments

Orders and subscription charges paid through Stripe or YooKassa. A payment
counts only once its provider confirms it: a signed notification or the
shopper's return page names the payment, and the payment fetched from the
provider decides. Confirming one already paid changes nothing.

```bash
mix igniter.install lagrange_payments
```

The library holds what every application shares and a version bump fixes:

- `LagrangePayments.Provider` and `LagrangePayments.Providers.*`: Stripe,
  YooKassa and a fake for tests and previews.
- `LagrangePayments.Notification`: mark an order paid once its provider says
  it is.
- `LagrangePayments.Renewal`: charge a saved method for a subscription period.
- `LagrangePayments.Webhook`: verify a webhook's signature over its raw body.
- `LagrangePayments.Fake`: Stripe for the application's tests, without the
  network.

The installer writes what the application owns: the `Order` resource, the
checkout, the confirmation page, the webhook route, the owner's orders page
and their tests.

## Configuration

```elixir
config :lagrange_payments,
  secret_key: System.get_env("STRIPE_SECRET_KEY"),
  webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")

# config/test.exs
config :lagrange_payments, req_options: [plug: LagrangePayments.Fake]
```
