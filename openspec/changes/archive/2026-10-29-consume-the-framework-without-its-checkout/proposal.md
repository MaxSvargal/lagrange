## Why

A product pins Lagrange as one git dependency and takes each package by
path into the checkout. Beyond that path, Reelsberry knows the checkout in
four more places:

- `lagrange.exs`, evaluated by `mix.exs`, `apps/*/mix.exs`, the test helper,
  `.gatehouse.exs` and a promoted test;
- `config/config.exs`, which imports the packages' `config/*.exs` files
  (`lagrange_platform/config/config.exs`, `lagrange_engine/config/config.exs`
  and `test_with_platform.exs`);
- `apps/reelsberry/test/test_helper.exs`, which names each package's
  `priv/repo/migrations` and the kernel's `dev/standalone/migrations`;
- and the duplicate starter installers, two of which share the same
  description.

A package's config file is that package's own suite configuration. A
product that imports it inherits whatever the package's suite needs, and
breaks when a path moves.

## What Changes

- Package defaults move to the read sites: the engine's project resource
  and tables, and the asset's project table. The package config files and
  the starter template stop writing them. The tenant's member resource and
  token calculation stay with the product, since Tenancy names no higher
  context (`platform/FR-012`); the starter writes them.
- `LagrangeTestKit.migration_paths/0` lists the migrations of each loaded
  Lagrange application, plus the kernel's standalone set when it is
  compiled. The starter's test helper calls it. Release migrations already
  read `Application.app_dir/2` through `Lagrange.Platform.Migrations.paths/1`.
- With `--packages`, the starter's `mix.exs` resolves the checkout in one
  private function, `lagrange/1`: `LAGRANGE_PATH`, else the checkout next
  to the packages directory.
- `lagrange_kernel.upgrade` migrates a product from the old layout:
  - it rewrites each `lagrange.exs` evaluation to the inline expression;
  - it folds `@lagrange` into `lagrange/1`;
  - it replaces package config imports with the imported files' contents,
    per environment;
  - it replaces the test helper's hardcoded migration list with
    `LagrangeTestKit.migration_paths/0`;
  - it drops `lagrange.exs` from `.gatehouse.exs` and deletes the file.
- `Lagrange.Product.Wiring.findings/1` lists every place a product still
  knows the checkout beyond its dependencies. `Ops.Starter` fails the
  starter on any finding.
- The installers say what each one does. `lagrange_platform.install` and
  `lagrange.install` delegate, and `lagrange.install` names its removal
  date.

## Non-Goals

- Registry versions in place of the git pin. That needs a hosted registry
  (`release-packages-to-a-private-registry`, `publish-packages-to-hex`).
- Editing Reelsberry or axonn. Each takes the upgrade at its next pin bump.
- Renaming the `AXONN_*` names (`retire-axonn-names`).

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-079`. A product knows the framework
  checkout only to resolve its dependencies.

## Impact

- `lagrange_kernel`: the starter, `lagrange_kernel.upgrade`, the installers
  and the defaults.
- `lagrange_engine` and `lagrange_storage`: the defaults.
- `lagrange_test_kit`: `migration_paths/0`.
- `lagrange_gen`: the deprecation date on `lagrange.install`.
- `ops`: the starter check.
- `README.md`.

## Consumers

- Reelsberry `config/config.exs`, `mix.exs`, `apps/*/mix.exs`,
  `apps/reelsberry/test/test_helper.exs` and `.gatehouse.exs`:
  `mix lagrange.upgrade <ref>` rewrites them.
- axonn: the same, once it pins Lagrange by ref.

Cost: one upgrade step that touches files the product owns, which the
product reviews before recording. Escape hatch: the old layout still
compiles, because the package config files stay as the packages' own suite
configuration.
