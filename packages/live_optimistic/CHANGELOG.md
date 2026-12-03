# Changelog

## Unreleased

- Depends on `lagrange_boundary` (compile time only): the package's boundary is `use Lagrange.Boundary`, whose exports are its modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

### Breaking

- `live_optimistic/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
