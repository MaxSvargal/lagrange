## ADDED Requirements

### Requirement: `platform/FR-106` — a generated app compiles its stylesheet with the Tailwind CLI and serves what it compiled

An app rendered from `LagrangeGen.Base`, on either render, SHALL compile
`assets/css/app.css` with the Tailwind CLI to `priv/static/assets/app.css`,
the path its root layout links. In development a watcher SHALL recompile
it when a source changes, and live reload SHALL pick up the result. The
app's `assets.deploy` alias SHALL compile it minified, so a publish, which
runs that alias, serves a compiled stylesheet. The app SHALL NOT need the
Tailwind browser build to style a page.

#### Scenario: the compiled stylesheet is the linked one {#platform/FR-106/S1}
- **WHEN** the base is rendered for `plain` and for `live`
- **THEN** each holds `assets/css/app.css`, a `tailwind` dependency and a `tailwind` profile whose output is `priv/static/assets/app.css`
- **AND** the root layout links `/assets/app.css`

#### Scenario: a utility a template uses is served {#platform/FR-106/S2}
- **WHEN** a generated app whose template uses a utility class runs `mix assets.deploy`
- **THEN** `priv/static/assets/app.css` holds that utility's rule
- **AND** the app serves it at `/assets/app.css`

#### Scenario: development recompiles {#platform/FR-106/S3}
- **WHEN** the base's `config/dev.exs` is read
- **THEN** the endpoint's watchers run the `tailwind` profile with `--watch`
- **AND** live reload watches `priv/static/assets/` stylesheets
