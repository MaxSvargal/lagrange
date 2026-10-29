## Context

Reelsberry is the shape this change migrates. It has a root `lagrange.exs`
holding `System.get_env("LAGRANGE_PATH") || Path.join(__DIR__,
"deps/lagrange")`. Three files evaluate it at compile time (the root
`mix.exs` and both `apps/*/mix.exs`), and three more at run time (the
config, the test helper and `.gatehouse.exs`). The config imports
`lagrange_engine/config/config.exs` and `test_with_platform.exs` in `:test`,
and `lagrange_platform/config/config.exs` and the engine's config
otherwise. Those files are the packages' own suite configuration, so the
product inherits the kernel suite's fixtures as well.

## Decisions

- **Defaults at the read site, not in `application/0 env:`.** The keys are
  nested keyword lists. A product's `config` replaces an `.app` env key
  whole, so a per-subkey default only holds where the key is read. The
  engine (`project`, `project_table`, `consumption_table`) and the asset
  (`project_table`) take their defaults where they read the key. The
  tenant's `member_resource` and `period_platform_tokens` stay with the
  product: a default would make Tenancy name Accounts or Metering
  (`platform/FR-012`).
  `ash_domains` stays with the product, because Ash checks it against the
  compiling application. The engine's `consumption` also stays: it differs
  by environment.
- **The upgrade inlines; it does not curate.** An existing product's
  behaviour must not change on a pin bump. The step evaluates the product's
  config per environment with `Config.Reader.read_imports!/2`. It keeps the
  imports under the checkout's `packages/` and expands each direct one
  statically. A nested `import_config` is followed, and only its guard is
  evaluated: `config_env()` and `Mix.Project.config()[:app]`. The step
  splices the files' source in place of the wiring statements, under a
  `case config_env()` when the environments differ. The product's own
  later statements still override, as before. The product owns the
  inlined lines afterwards and can delete the ones it does not need.
- **Text splicing over AST rewriting.** The step cuts and splices source
  ranges with Sourceror (`Sourceror.get_range/1`), so comments and layout
  survive in both the product's files and the inlined package files.
- **One expression.** Every `"<rel>lagrange.exs" |> Path.expand(__DIR__) |>
  Code.eval_file() |> elem(0)` becomes `(System.get_env("LAGRANGE_PATH") ||
  Path.expand("<rel>deps/lagrange", __DIR__))`. Without `Path.expand`, as in
  `.gatehouse.exs`, which runs from the root, it becomes
  `"<rel>deps/lagrange"`. In a `mix.exs`, the `@lagrange` attribute folds
  into `lagrange/1`. The gatehouse needs no option, since its config takes
  the same expression.
- **Migrations from the loaded applications.** The test kit does not
  depend on the kernel. `migration_paths/0` therefore reads each loaded
  `lagrange_*` application's `priv/repo/migrations`. It reaches
  `Lagrange.Platform.Standalone.migrations_path/0` only when that module is
  compiled, which in a product means `:test`.
- **One starter entry point.** `lagrange_kernel.install` writes the starter.
  `lagrange_platform.install` is the name `mix igniter.install
  lagrange_platform` looks up, and delegates to it. `lagrange.install` has
  no removal date yet. It gets one, `2026-12-31`, the date the other
  split-era shims carry, so the deprecations gate counts it.

## Reuse record

- `Lagrange.Product.Upgrade.run/5` keys the step to its commit.
- `Config.Reader.read_imports!/2` finds the imports.
- The starter's `Lagrange.Platform.Starter.files/2` and the installer's
  `Function.move_to_defp` plus `Common.add_code` add `lagrange/1`.
- `Lagrange.Platform.Migrations.paths/1` already serves release migrations.
- `Ops.Starter.check/2` already compiles and tests the starter. It gains
  the findings check.

## Enforcement

- `platform/FR-079/S1`: a kernel test over `Starter.files/2`, plus
  `Ops.Starter.check/2` in `prepush`.
- `platform/FR-079/S2`: a kernel test runs the upgrade on a
  Reelsberry-shaped fixture and compares each environment's configuration
  before and after with `Config.Reader.read!/2`. Also a manual run: a scratch
  product upgraded, compiled and tested.
- `platform/FR-079/S3`: the fault injection below.

## Risks / Trade-offs

- **A product whose wiring the step does not recognise.** The step changes
  nothing it cannot parse, and reports it. `findings/1` still names the
  file, so the reviewer sees what is left.
- **`__DIR__` in an inlined file now names the product's config
  directory.** Storage's test `Filesystem` root moves from the package's
  `tmp/` to the product's. That is the product's own tree, so the move is
  intended.
