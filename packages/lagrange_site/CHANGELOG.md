# Changelog

## Unreleased

- `mix lagrange_site.refresh_font_catalog` regenerates the embedded font catalog.

### Breaking

- `LagrangeFonts.FontCatalog.path/0`, `render/1` and `source/0` are internal;
  `mix lagrange_site.refresh_font_catalog` is their only caller.

- `Robots.agent/0` defaults to `lagrange-reference`; set
  `config :lagrange_site, :robots_agent` to keep another name.

- `LagrangeFonts.*` moved in from `lagrange_fonts` under the same names; the
  package gains `brotli` and `priv/fontsource_catalog.json`.

### Breaking

- Removed, as nothing in Lagrange or its products calls them:
  `LagrangeSite.Fetch.max_bytes/0` and `LagrangeSite.Fetch.max_hops/0`.
