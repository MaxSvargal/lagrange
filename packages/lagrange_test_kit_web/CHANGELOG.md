# Changelog

## Unreleased

### Added

- `Lagrange.TestKit.SignIn.sign_in/3` and `live_as/4` sign a member in for a
  LiveView test with the platform accounts' session; a member with no tenant
  fails naming the member, before any request (`testing/FR-1183`).

### Breaking

- `lagrange_test_kit_web/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
