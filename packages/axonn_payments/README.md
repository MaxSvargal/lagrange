# AxonnPayments

One-off payments through Stripe Checkout. An order counts as paid only once
Stripe confirms it: by a signed `checkout.session.completed` webhook event or
by the shopper's return page asking Stripe, whichever comes first. Confirming
an order already paid changes nothing.

```bash
mix igniter.install axonn_payments
```

The library holds what every application shares and a version bump fixes:

- `AxonnPayments.Stripe`: create and retrieve a Checkout Session.
- `AxonnPayments.Webhook`: verify a webhook's signature over its raw body.
- `AxonnPayments.Confirm`: mark an order paid once Stripe says it is.
- `AxonnPayments.Fake`: Stripe for the application's tests, without the
  network.

The installer writes what the application owns: the `Order` resource, the
checkout, the confirmation page, the webhook route, the owner's orders page
and their tests.

## Configuration

```elixir
config :axonn_payments,
  secret_key: System.get_env("STRIPE_SECRET_KEY"),
  webhook_secret: System.get_env("STRIPE_WEBHOOK_SECRET")

# config/test.exs
config :axonn_payments, req_options: [plug: AxonnPayments.Fake]
```
