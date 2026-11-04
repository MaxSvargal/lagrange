## Why

An application Axonn materializes loads the `@tailwindcss/browser` build,
which logs "should not be used in production" on every page load, in the
preview and in the published app. The base template already declares a
Tailwind CLI build, but only for the `live` render, and it writes
`priv/static/assets/css/app.css` while the root layout links
`/assets/app.css`. What the CLI compiles is never served, and a publish
compiles nothing, so a product cannot switch its apps to the CLI.

## What Changes

- Both renders of `priv/base/` get the `tailwind` dependency, its config
  and `assets/css/app.css`. `assets/js/` and esbuild stay `live` only.
- The Tailwind output is `priv/static/assets/app.css`, the path the root
  layout links.
- `config/dev.exs` runs a Tailwind watcher, and live reload watches the
  compiled stylesheet.
- `mix.exs` gets an `assets.deploy` alias that compiles the stylesheet
  minified, and the scripts for `live`. The publish build already runs
  `mix assets.deploy` when the alias exists
  (`Lagrange.Hosting.Publish.Phases.release_command/0`), so that alias
  is the publish's Tailwind step.

## Non-Goals

- No change to `Lagrange.Hosting.Publish.Phases`.
- No digesting of static files and no `cache_static_manifest`.
- No change to a product's own asset pipeline.
- Nothing about what a product writes into `assets/css/app.css`. That is
  the product's change (Axonn: `compile-the-materialized-stylesheet`).

## Capabilities

### New Capabilities

### Modified Capabilities
- `platform`: adds `platform/FR-106`, a generated app compiles its
  stylesheet with the Tailwind CLI and serves what it compiled.

## Impact

- `packages/lagrange_gen/priv/base/`: `mix.exs.eex`,
  `config/config.exs.eex`, `config/dev.exs.eex`, and `assets/css/app.css`
  written for both renders.
- `LagrangeGen.Base.files/3`: writes `assets/js/` for `live` only.
- `packages/lagrange_gen/test/golden/*.golden` are re-recorded.
- Lands with Axonn's change. Axonn writes its lifted CSS to
  `priv/static/assets/app.css` today, which the new output path would
  overwrite. Axonn moves that CSS into `assets/css/app.css` in the same
  pin bump.

## Consumers

- Axonn: `apps/axonn/lib/axonn/design/materializer/scaffold.ex` renders
  `LagrangeGen.Base` for every materialized application.
- `mix lagrange_gen.new` apps, which link `/assets/app.css` and get an
  empty file there today.

Cost: one dependency and one alias for `plain` apps, no new module.
Escape hatch: a product overrides `assets/css/app.css` or the `tailwind`
config in the files it writes over the base.
