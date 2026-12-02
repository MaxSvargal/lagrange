# Changelog

## Unreleased

- Depends on `lagrange_boundary` at compile time: `LagrangeSite` and `LagrangeFonts` are `use Lagrange.Boundary` with Boundary's checks on, no longer opted out, and export the modules tagged `tier: :public` or `tier: :extension` (`platform/FR-144`). `LagrangeFonts` lists `LagrangeSite` in `deps:` for `LagrangeSite.Fetch`.
- `mix lagrange_site.refresh_font_catalog` regenerates the embedded font catalog.

### Breaking

- `lagrange_site/*`: a module whose text moduledoc carries no `tier:` tag is
  internal now (`platform/FR-088`, change `state-the-public-surface`), so its
  rows leave `api.snapshot`. A module a product needs is tagged
  `@moduledoc tier: :public`; `mix gatehouse.tier --surface` lists what a
  product may name.

- `LagrangeFonts.FontCatalog.path/0`, `render/1` and `source/0` are internal;
  `mix lagrange_site.refresh_font_catalog` is their only caller.

- `Robots.agent/0` defaults to `lagrange-reference`; set
  `config :lagrange_site, :robots_agent` to keep another name.

- `LagrangeFonts.*` moved in from `lagrange_fonts` under the same names; the
  package gains `brotli` and `priv/fontsource_catalog.json`.

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeSite.Fetch.max_bytes/0` and `LagrangeSite.Fetch.max_hops/0`.
