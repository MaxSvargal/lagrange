## Why

A product author who builds on Lagrange copies five pieces of build glue
from Axonn. Each one knows where the framework checkout sits, which
packages have migrations, or what a release must hold. The framework
knows all of this already. Read on 2026-11-21 (Axonn 3c750c545, unchanged
in these files at dafedc976; Reelsberry 9cc7d9279):

| Glue | Where | What breaks without it |
|---|---|---|
| Kit asset paths | `axonn@3c750c545:config/config.exs:3`, `axonn@3c750c545:config/config.exs:165-175`, `axonn@3c750c545:config/config.exs:435-442`, `axonn@3c750c545:config/dev.exs:3`, `axonn@3c750c545:config/dev.exs:155-166`, `reelsberry@9cc7d9279:config/config.exs:21-49` | esbuild cannot resolve `lagrange_web_kit` or `live_optimistic`, and live reload misses kit edits |
| Kit class sources | `axonn@3c750c545:apps/axonn_web/assets/css/app.css:32`, `axonn@3c750c545:apps/axonn_admin/assets/css/app.css:9` | Tailwind drops every class that only a kit template uses |
| Layered rollback and codegen | `axonn@3c750c545:apps/axonn/mix.exs:121-123`, `axonn@3c750c545:apps/axonn/mix.exs:129-143`, `axonn@3c750c545:apps/axonn/mix.exs:146-177` | `ecto.rollback` sees only the product's migrations, and `ash.codegen` writes hosting's tables nowhere |
| COMMIT and seeds steps | `axonn@3c750c545:mix.exs:102`, `axonn@3c750c545:mix.exs:108-115`, `axonn@3c750c545:mix.exs:138-160`, `reelsberry@9cc7d9279:mix.exs:18`, `reelsberry@9cc7d9279:mix.exs:105-109` | `release.sh` refuses the release (`packages/lagrange_host/priv/bin/release.sh:252`), and a release ships the dev seeds |
| Sandbox boot | `axonn@3c750c545:mix.exs:118-136`, `axonn@3c750c545:mix.exs:162-164` | a BEAM sandbox has no `$ROOT/bin/start.boot` to boot from |
| Prod env for config tests | `axonn@3c750c545:apps/axonn/test/axonn/design/reference/discovery_config_test.exs:31-53`, `axonn@3c750c545:apps/axonn/test/axonn/design/reference/images_config_test.exs:26-48`, `axonn@3c750c545:apps/axonn/test/axonn/routing/origin_config_test.exs:33-53` | a prod config test fails at a pin that adds a required row, as `LAGRANGE_SECRET_KEY` did (`packages/lagrange_kernel/lib/lagrange/platform_kernel.ex:189`) |

Details:

- The two path forms disagree. Axonn's config reads `LAGRANGE_PATH`, but
  both of its `app.css` files hard-code `deps/lagrange/packages`. With
  `LAGRANGE_PATH` set, esbuild bundles one checkout while Tailwind scans
  another. `platform/FR-079` already says a product names the checkout
  only in `mix.exs`. `Lagrange.Product.Wiring` looks only for
  `lagrange.exs` (`packages/lagrange_kernel/lib/lagrange/product/wiring.ex:225-246`),
  so it misses both forms.
- The framework already lists the layers.
  `Lagrange.Platform.Migrations.paths/1`
  (`packages/lagrange_kernel/lib/lagrange/platform_migrations.ex:30-48`)
  backs `mix lagrange.migrate`
  (`packages/lagrange_kernel/lib/mix/tasks/lagrange.migrate.ex:21-44`).
  No task reuses it for a rollback, a status listing or codegen, so Axonn
  restates the six package names twice.
- Neither starter sets the releases up. `release.sh` requires the
  release's `COMMIT` to equal the sha it built. The kernel reads that file
  (`packages/lagrange_kernel/lib/lagrange/platform_release.ex:34-45`).
  The product starter's `mix.exs`
  (`packages/lagrange_kernel/priv/templates/starter/mix.exs:4-14`)
  declares no release, so a starter product that deploys with
  `lagrange_host` stops at the COMMIT check. Axonn's step prefers `git
  rev-parse HEAD` over `LAGRANGE_RELEASE_COMMIT`. Reelsberry's reads only
  the variable. Axonn also writes a `LAGRANGE_COMMIT` file that nothing
  reads.
- Axonn's seeds step cites `deployment/FR-005/S2`, which is no Lagrange
  requirement.
- The prod config tests restate a dozen variables each by hand, and none of them
  lists `LAGRANGE_SECRET_KEY`. Every required variable is already a row of
  `Lagrange.Product.Names`, through `required_in:`
  (`packages/lagrange_kernel/lib/lagrange/product/names.ex:15-29`).
  `Lagrange.Product.Runtime` reads those rows through `Lagrange.Env`
  (`packages/lagrange_kernel/lib/lagrange/product/runtime.ex:42`), which
  honours `LagrangeTestKit.Env.with_env/1`
  (`packages/lagrange_test_kit/lib/lagrange_test_kit/env.ex:17`). So the
  framework can supply the list.

## What Changes

- **Kit assets come from the dependency paths** (`platform/FR-321`).
  - A product's config reaches a Lagrange package's assets through
    `Mix.Project.deps_paths()`, as the starter already does for the
    dotenv import.
  - `mix lagrange_web_kit.sources` writes a gitignored
    `assets/css/lagrange_sources.css`. It holds one `@source` line for
    each Lagrange dependency of the app whose `lib/` holds templates, and
    `app.css` imports it.
  - `mix lagrange_web_kit.upgrade` wires the import, the ignore line and
    the asset aliases.
- **Wiring names a checkout path in config and CSS** (`platform/FR-331`).
  The finding names the file, the line and the replacement. No finding
  fails a build.
- **Rollback and status over every layer** (`platform/FR-329`).
  `mix lagrange.rollback` and `mix lagrange.migrations` run `ecto.rollback`
  and `ecto.migrations` over `Lagrange.Platform.Migrations.paths/1`.
- **Codegen per layer** (`platform/FR-330`). `mix lagrange.codegen` runs
  `ash.codegen` for each layer that has its own migrations. A running
  extension that has no migrations directory folds its domains into the
  product layer. A layer inside a fetched `deps/` is checked, not written.
- **Release steps** (`deployment/FR-517`).
  - `Lagrange.Platform.Release.Steps.write_commit/1` writes `COMMIT`:
    `LAGRANGE_RELEASE_COMMIT` first, else `git rev-parse HEAD`, else
    `unknown`.
  - `strip_seeds/1` removes `lib/*/priv/repo/seeds.exs`.
  - The product starter declares a release with both steps.
- **Sandbox boot step** (`hosting/FR-009`). `Lagrange.Hosting.Release.sandbox_boot/1`
  writes the kernel-and-stdlib `bin/start.boot` with root-relative paths,
  and `lagrange_hosting.install` adds the step.
- **Prod config tests get the framework's required env**
  (`testing/FR-1463`).
  - `Lagrange.Product.Names.example_env(product, env)` returns a valid
    value for every registered variable required in `env`. A row with a
    shape declares an `example:` value.
  - A product test passes the map to `with_env/1`.
  - A test in `lagrange_hosting`, whose dependencies hold every package
    with a prod-required row, proves the map satisfies them all.

## Non-Goals

- A node test harness for kit JavaScript (Axonn's `kit_alias.mjs`). It is
  a product test tool, not build glue.
- Rewriting a product's config in `lagrange_kernel.upgrade`. Wiring names
  each line, and the two products change by hand.
- Generating framework migrations from a product. Lower layers are
  written only under `LAGRANGE_PATH`, where the author owns the checkout.
- A `LAGRANGE_COMMIT` file. Nothing reads one.
- The generated-app base in `lagrange_gen`. Its apps deploy through
  hosting, not `release.sh`.

## Capabilities

### New Capabilities

None.

### Modified Capabilities

- `platform`: adds `platform/FR-321`, `platform/FR-329`, `platform/FR-330`
  and `platform/FR-331`, beside `platform/FR-047` and `platform/FR-079`.
- `deployment`: adds `deployment/FR-517`, beside `deployment/FR-020`.
- `hosting`: adds `hosting/FR-009`.
- `test-kit`: adds `testing/FR-1463`, beside `testing/FR-025` and
  `testing/FR-049`.

## Impact

- `lagrange_web_kit`:
  - `Mix.Tasks.LagrangeWebKit.Sources`;
  - `lagrange_web_kit.upgrade`.
- `lagrange_kernel`:
  - `Lagrange.Product.Wiring`;
  - `Lagrange.Product.Names` (`example:` and `example_env/2`);
  - three Mix tasks;
  - `Lagrange.Platform.Release.Steps`;
  - the starter's `mix.exs` and its README.
- `lagrange_hosting`:
  - `Lagrange.Hosting.Release`;
  - `lagrange_hosting.install`.
- A test in `lagrange_hosting` over the framework's rows.

## Consumers

- **Axonn** deletes:
  - the `lagrange` lines in `config/config.exs` and `config/dev.exs`;
  - the two `@source` lines;
  - `layered/2` and `codegen_per_layer/1`;
  - its four release step functions;
  - the hand env maps in three tests.

  Cost: about 190 lines removed, and one `assets/css/lagrange_sources.css`
  ignored per app.
  Escape hatch: any piece can stay. Wiring reports only the path forms,
  and nothing refuses them.
- **Reelsberry** deletes the three `LAGRANGE_PATH` reads and its
  `write_commit/1`.
  Cost: the same, without hosting.
  Escape hatch: the same.

## Assumptions

- In an umbrella root's config, `Mix.Project.deps_paths()` includes the
  dependencies of the children. Task 1.1's umbrella fixture checks this.
- `Mix.Release.make_boot_script/4` keeps its 1.18 signature.
- Every framework row that `required_in: [:prod]` and that has a parse
  or a byte size can be given a fixed example value.
