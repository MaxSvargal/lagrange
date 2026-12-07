# Changelog

## Unreleased

- A provider takes an organization's own credentials for one call (`platform/FR-362`): every provider function takes trailing options, `config/1` turns an account's credentials and settings into them, none of its credentials read from the release, and `PaymentProviders.Provider.apply_with/4` calls a function with them. Stripe, YooKassa, Tochka and AmeriaBank state `credential_fields/0`, `config/1` and, where they have per-account settings, `settings_schema/0`; `PaymentProviders.Provider.features/1` answers `:one_time`, `:recurring`, `:refund` and `:receipt`. `PaymentProviders.Http` hands each call to the options' `on_exchange`.

### Breaking

- `LagrangePayments.Provider.using/3` and `using/4` are gone, with
  `LagrangePayments.Config.with_env/2`: a call takes an account's
  credentials as explicit options, never from the process
  (`platform/FR-362`). Pass `provider.config(credentials)` to
  `PaymentProviders.Provider.apply_with/4`; `mix lagrange_kernel.upgrade`
  names each call.

- The provider clients, money, notification, renewal, webhook and the fake
  move to the open `payment_providers` package (`billing/FR-1955`, change
  `slim-lagrange-payments-onto-the-open-provider-package`). Each
  `LagrangePayments.*` module keeps a deprecated alias until 2027-03-01
  (`billing/FR-1956`). Provider configuration moves from
  `config :lagrange_payments` to `config :payment_providers`;
  `trusted_proxies` stays. `LagrangePayments.Clock` becomes
  `PaymentProviders.Providers.Fake.now/0`, `travel/1` and `reset_clock/0`.

- `lagrange_payments/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
