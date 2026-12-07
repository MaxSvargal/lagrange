# payment_providers usage rules

## Money

- Amounts are integers in the currency's minor unit (`total_cents`,
  `unit_cents`, `amount`): 1050 is 10.50 USD, 500 is 500 JPY. Never floats.
  (advisory: an amount's type is the caller's; the providers' tests pin the unit)
- Convert only through `PaymentProviders.Money`: `exponent/1`, `normalize/1`,
  `to_decimal_string/2`, `from_decimal_string/2`. A provider's own scale
  (ISK and UGX in hundredths at Stripe) stays inside the provider.

## Paid only through confirmation

- An order or a subscription charge is paid only when the provider's
  fetched payment is `:succeeded` for its exact amount and currency:
  `PaymentProviders.Notification.handle/3` or `confirm/3` for orders,
  `PaymentProviders.Renewal.step/3` for saved-method charges.
- Never mark anything paid from a webhook body, a return URL parameter or a
  provider's `start/3` answer. They only say which payment to fetch.
  (advisory: the paths that mark paid are this package's; `notification_test.exs` pins them)
- `Renewal.step/3` answers `{:mismatch, charge, payment}` for a payment of
  another amount: keep the charge pending, never retry it.
  (advisory: what a caller does with the answer is its own; `recurring_test.exs` pins the answer)

## Webhooks

- Read the raw body with `PaymentProviders.BodyReader` as the endpoint's
  `body_reader`, for the webhook paths only; `Notification` reads
  `conn.assigns[:raw_body]`.
- Stripe's signature is checked by `PaymentProviders.Webhook.verify/4`; an
  unverified request changes nothing.

## Idempotency keys

- Use only `PaymentProviders.Provider.key/1` (an order's attempt),
  `Provider.refund_key/2` (an order's nth refund) and
  `PaymentProviders.Renewal.key/3` (a period's attempt). Never a random or
  time-based key: a retry must reuse the key so nothing is charged twice.
  (advisory: a caller's key is its own; `provider_test.exs` pins the keys this package makes)

## Providers

A provider implements `PaymentProviders.Provider`: `id/0`, `name/0`,
`configured?/0`, `mode/0`, `currencies/0`, `start/3,4`, `notification/3`,
`refused_status/0`, `payment/1`, `refund/3`, `refund_status/1`,
`secrets/0`, `hosts/0`, `charge/3`, and optionally `recurring?/0` and
`notifies?/0`. Outcomes:

- `start`: `{:ok, %{ref:, redirect:}}` or `{:error, reason}`;
- `notification`: `{:ok, ref}`, `:ignore` or `{:error, :unverified}`;
- `payment`: `{:ok, %{status: :succeeded | :pending | :canceled, amount:,
  currency:, order_id:}}` (plus `method:` once saved);
- `charge`: `{:ok, ref}`, `{:requires_action, ref, url | nil}`,
  `{:declined, reason}` or `{:error, reason}`;
- `refund_status`: `{:ok, :pending | :succeeded | :canceled}`.

`Provider.offered/1` picks the providers for a currency;
`Provider.fetch/1` finds one by id.

## Configuration (`config :payment_providers`)

- `secret_key`, `webhook_secret`: Stripe (`STRIPE_SECRET_KEY`,
  `STRIPE_WEBHOOK_SECRET`).
- `yookassa: [shop_id:, secret_key:, vat_code:]`; with `vat_code` set,
  payments carry a receipt and need the buyer's email.
- `ameriabank: [client_id:, username:, password:, mode:, bindings:,
  language:, currencies:]` (`AMERIABANK_*`); AmeriaBank also needs
  `order_numbers`, an `PaymentProviders.OrderNumbers` source, and opens its
  description with `app_name`. `currencies` (`AMERIABANK_CURRENCIES`) is a
  comma list of AMD, EUR, USD and RUB, AMD when unset; an order in another
  currency is refused before the bank. Test mode takes exactly 10 AMD and
  reports the order's own amount and currency; a ref carries its mode, so a
  started payment stays on the host it began on.
- `tochka: [jwt:, customer_code:, merchant_id:, vat_type:, webhook_key:]`
  (`TOCHKA_*`): rubles only, by card or SBP; the JWT `sandbox.jwt.token`
  is Tochka's sandbox. With `vat_type` set, payments carry a receipt and
  need the buyer's email (`PaymentProviders.Providers.Tochka.receipts?/0`). Its webhooks are JWTs checked against Tochka's
  published key (`webhook_key` replaces it) and arrive only once the
  merchant registers the URL with Tochka, so the sweep asks as well.
- `providers`: ids in order (`PAYMENT_PROVIDERS`); unset, Stripe, YooKassa,
  AmeriaBank, then Tochka.
- `fake`: offers `PaymentProviders.Providers.Fake` while no real provider is
  configured.
- `req_options`, `yookassa_req_options`, `ameriabank_req_options`,
  `tochka_req_options`: merged
  into every request.
- `trusted_proxies`: CIDRs whose forwarded address is believed.

## One account's credentials

Every provider function takes trailing `opts`, read before
`config :payment_providers`: `Stripe.payment/2`, like every provider's `payment/2`, is `payment/1` with them. `provider.config(credentials)` turns one
account's credentials and settings (`credential_fields/0`,
`settings_schema/0`) into such options, a missing credential `nil`, so a call
for that account never reads the application's credentials.
`PaymentProviders.Provider.apply_with(provider, function, args, opts)` calls
a function with them, and `PaymentProviders.Notification.handle/4` takes
them too. `on_exchange:` in `opts`, a one-argument function, is handed each
HTTP exchange as `%{request:, answer:, outcome:, duration_ms:}`.

## Confirming a started payment

A provider whose `notifies?/0` is false (AmeriaBank, Tochka, the fake) never tells
the application of a payment: an installed application asks again through
`<App>.Payments.reconfirm_due/0`, which `<App>.Payments.Sweep` runs every
minute, for 25 hours after each payment started. Its return page reads
`:confirming`, not unpaid, while such a provider reports the payment
started.

## Fake and Clock

`PaymentProviders.Providers.Fake` and `PaymentProviders.Clock.travel/1` are for
tests and previews only: the fake is offered, and the clock moves, only
while `fake` is true and no real provider is configured.

## Testing

- Point Stripe at the test plug: `req_options: [plug: PaymentProviders.Fake]`,
  or a function plug for one answer. YooKassa takes
  `yookassa_req_options: [plug: ...]`.
- Call `PaymentProviders.Fake.reset/0`, `PaymentProviders.Providers.Fake.reset/0`
  and `PaymentProviders.Clock.reset/0` in `setup`; their state is global, so
  such tests are `async: false`.
