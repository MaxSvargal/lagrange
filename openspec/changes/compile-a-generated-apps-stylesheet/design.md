## Context

`priv/base/config/config.exs.eex` declares a `tailwind` profile only when
`@live?`, with `--output=priv/static/assets/css/app.css`. The root layout
links `/assets/app.css`, and `mix lagrange_gen.new` writes an empty file
there. `config/dev.exs.eex` watches with esbuild only. The publish build
runs `mix assets.deploy` when the app defines it, and no generated app
does. The sandbox image ships the CLI at `MIX_TAILWIND_PATH`
(`/opt/bin/tailwind`, 4.1.12), the version the profile pins.

## Goals / Non-Goals

**Goals:** the CLI's output is the stylesheet the layout links, in
development and in a publish, on both renders.

**Non-Goals:** see the proposal.

## Reuse record

- The `tailwind` hex package (`Tailwind.install_and_run/2`, `mix tailwind`)
  already in the `live` base. Both renders take it as it is.
- `Lagrange.Hosting.Publish.Phases.release_command/0` already runs
  `mix assets.deploy` when the alias exists. The alias is the publish
  step, so the hosting package does not change.
- Phoenix's own generator shape for the watcher and the alias
  (`tailwind: {Tailwind, :install_and_run, [app, ~w(--watch)]}`).

## Decisions

**The output moves, the link stays.** `/assets/app.css` is what the root
layout links and what Axonn's tests and the studio read, so the profile's
output becomes `priv/static/assets/app.css`.

**Both renders compile.** A `plain` app is a website and is styled with
the same utilities. `assets/css/` is written for both renders and
`assets/js/` for `live` only.

**The alias is the publish step.** `assets.deploy` runs
`tailwind <app> --minify` and nothing else: the script bundle's build is
not part of this change.

**Enforcement.** The golden files under `packages/lagrange_gen/test/golden/`
and `packages/lagrange_gen/test/lagrange_gen/stylesheet_test.exs`.

## Risks / Trade-offs

- A publish host without `MIX_TAILWIND_PATH` makes `mix tailwind` try to
  download the binary. The sandbox sets it. Task 2.2 checks the publish
  step's environment.
- The empty `priv/static/assets/app.css` from `mix lagrange_gen.new` is
  overwritten by the first build. It stays.
