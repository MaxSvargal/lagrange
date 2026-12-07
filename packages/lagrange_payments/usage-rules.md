# lagrange_payments usage rules

## The provider package

- Money, confirmation, webhooks, idempotency keys, providers and the fake
  live in `payment_providers`: follow its usage rules, and call
  `PaymentProviders.*`.
- `LagrangePayments.*` names other than `LagrangePayments.RemoteIp` are
  deprecated aliases of `PaymentProviders.*`, removed after 2027-03-01.
  Never write a new call to one.

## Configuration

- Provider keys (`secret_key`, `webhook_secret`, `yookassa`, `ameriabank`,
  `tochka`, `providers`, `fake`, `order_numbers`, the `*_req_options`) are
  `config :payment_providers`.
- `config :lagrange_payments, trusted_proxies:` lists the CIDRs whose
  forwarded address `LagrangePayments.RemoteIp.client/1` believes. Pass that
  address to `PaymentProviders.Notification.handle/4` as `remote_ip:`.

## Confirming a started payment

A provider whose `notifies?/0` is false (AmeriaBank, Tochka, the fake) never
tells the application of a payment: an installed application asks again
through `<App>.Payments.reconfirm_due/0`, which `<App>.Payments.Sweep` runs
every minute, for 25 hours after each payment started. Its return page
reads `:confirming`, not unpaid, while such a provider reports the payment
started.

## Testing

- Point Stripe at the test plug: `config :payment_providers, req_options:
  [plug: PaymentProviders.Fake]`.
- Call `PaymentProviders.Fake.reset/0`,
  `PaymentProviders.Providers.Fake.reset/0` and
  `PaymentProviders.Providers.Fake.reset_clock/0` in `setup`; their state is
  global, so such tests are `async: false`.
