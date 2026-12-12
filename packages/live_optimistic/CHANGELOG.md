# Changelog

## Unreleased

- The shell (`web-shell/FR-1955` to `FR-1960`, change `paint-visited-places-at-once-and-open-them-offline`): `install()` and `data-optimistic-shell` paint a visited location at once from an IndexedDB snapshot, invalidate snapshots on `live_optimistic:invalidate`, open visited locations offline through `LiveOptimistic.ServiceWorker`, and queue offline presses with `optimistic_key` for replay. The `:offline` option (`"decline"`) keeps a control's decline. A refusal's `reason` is shown in `data-optimistic-refusal`.
- Depends on `lagrange_boundary` (compile time only): the package's boundary is `use Lagrange.Boundary`, whose exports are its modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`).

### Breaking

- `live_optimistic/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.
