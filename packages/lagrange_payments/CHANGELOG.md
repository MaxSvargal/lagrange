# Changelog

## Unreleased

- A provider takes an organization's own credentials for one call (`platform/FR-362`): `LagrangePayments.Provider.using(provider, credentials, [on_exchange: fun], fun)` runs `fun` with them over the release's environment, which stays the default for the platform's own billing. Stripe, YooKassa, Tochka and AmeriaBank state `credential_fields/0` and `config/1`; `LagrangePayments.Provider.features/1` answers `:one_time`, `:recurring`, `:refund` and `:receipt` from the provider. `LagrangePayments.Http` hands each call to `on_exchange` when set, and `LagrangePayments.Config.with_env/2` sets values for the calling process.

### Breaking

- `lagrange_payments/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
