# Changelog

## Unreleased

### Added

- Every provider function takes trailing options read before the application's
  environment; `config/1` turns one account's credentials and settings into
  them with no credential read from the application, `settings_schema/0`
  states a provider's per-account settings, `credential_fields/0` its
  credentials, and `PaymentProviders.Provider.apply_with/4` calls a function
  with options. `on_exchange:` in the options is handed each HTTP exchange.

### Breaking

- `payment_providers/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
