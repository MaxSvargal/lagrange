## Why

The operator asked for Tochka Bank as a supported payment system of the
platform, and as Axonn's default one. The payments package lists Stripe,
YooKassa and AmeriaBank (`packages/lagrange_payments/lib/lagrange_payments/provider.ex`
line 109) and takes rubles only through YooKassa; a merchant with a Tochka
account and its internet acquiring cannot take payment through the
platform at all (see the design's `## Evidence`).

## What Changes

- A provider `LagrangePayments.Providers.Tochka` over Tochka's internet
  acquiring API (`/acquiring/v1.0`): a payment link per order attempt,
  the payment read, a refund, and the `acquiringInternetPayment` webhook
  verified by Tochka's RS256 key. Rubles only; its JWT key
  `sandbox.jwt.token` puts it in test mode against Tochka's sandbox.
- With a VAT type set, payments carry a 54-FZ receipt and need the
  buyer's email, as YooKassa's do.
- The provider trusts the Russian Trusted Root CA, which signs Tochka's
  hosts and is in no default trust store.
- Tochka keeps no cards for this provider, and its webhooks arrive only
  once the merchant registers one, so its payments are reconfirmed by
  the sweep (`notifies?/0` false) and plans through it are prepaid
  (`billing/FR-029`).
- The provider is listed among the package's providers, declared for
  generated applications (secrets, settings, host, next step), its host
  is a known host, and the installer writes its runtime configuration.

## Consumers

- Axonn, which makes Tochka its declared provider.
- Every generated application that takes payments in rubles.

## Impact

`packages/lagrange_payments` (provider, stub, tests, `priv/axonn.yaml`,
installer, usage rules), `packages/lagrange_billing` (settings),
`packages/lagrange_hosting` (known hosts).
