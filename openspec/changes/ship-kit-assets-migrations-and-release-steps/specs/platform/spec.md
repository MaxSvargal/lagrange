## ADDED Requirements

### Requirement: `platform/FR-321` - a product reaches a kit's assets through its dependency paths

A product's config SHALL reach a Lagrange package's asset or template
directory through `Mix.Project.deps_paths()`. Examples are an esbuild
`--alias`, a `NODE_PATH` entry and a live-reload directory.
`mix lagrange_web_kit.sources [APP_DIR]` SHALL write
`assets/css/lagrange_sources.css` in each app directory that has
`assets/css/app.css`. The file SHALL hold one `@source` line, relative to
the file, for each Lagrange dependency of the app whose `lib/` holds a
`.heex` file or a `~H` sigil. The task SHALL leave the file untouched
when its content would not change. `mix lagrange_web_kit.upgrade` SHALL add
these things, each once:

- the `@import "./lagrange_sources.css";` line in `app.css`;
- the file to `.gitignore`;
- the task before `tailwind` in the `assets.setup`, `assets.build` and
  `assets.deploy` aliases.

#### Scenario: the alias follows the checkout {#platform/FR-321/S1}
- **GIVEN** a fixture umbrella whose child app takes `lagrange_web_kit` through `lagrange/1`, and whose root config writes `--alias:lagrange_web_kit=#{Mix.Project.deps_paths()[:lagrange_web_kit]}/assets`
- **WHEN** the config is read with `LAGRANGE_PATH` naming a fixture clone, and again with it unset
- **THEN** the alias names the clone's `packages/lagrange_web_kit/assets` the first time and `deps/lagrange/packages/lagrange_web_kit/assets` the second

#### Scenario: the sources file names each templated dependency {#platform/FR-321/S2}
- **GIVEN** an app that depends on `lagrange_web_kit`, `lagrange_admin_kit` and `lagrange_engine`, where only the two kits' `lib/` hold templates
- **WHEN** `mix lagrange_web_kit.sources` runs
- **THEN** `assets/css/lagrange_sources.css` holds two `@source` lines that resolve to the two kits' `lib/` directories, and no line for `lagrange_engine`

#### Scenario: an unchanged file is not rewritten {#platform/FR-321/S3}
- **GIVEN** the file written by S2
- **WHEN** the task runs again with the same dependencies
- **THEN** the file's modification time is unchanged

#### Scenario: the upgrade wires it once {#platform/FR-321/S4}
- **GIVEN** a product app with `assets/css/app.css` and an `assets.build` alias
- **WHEN** `mix lagrange_web_kit.upgrade` runs twice
- **THEN** `app.css` imports the sources file once, `.gitignore` lists it once, and `assets.build` runs `lagrange_web_kit.sources` once, before `tailwind`

### Requirement: `platform/FR-331` - Wiring names a checkout path in config and stylesheets

`Lagrange.Product.Wiring.findings/1` SHALL name each line in
`config/*.exs` that reads `LAGRANGE_PATH` or builds a path into
`deps/lagrange/packages`. It SHALL name the same in `**/assets/**/*.css`.
Each finding SHALL carry the file, the line and the replacement: a
`Mix.Project.deps_paths()` lookup for config, and the
`lagrange_sources.css` import for a stylesheet. No finding SHALL fail a
build.

#### Scenario: a config read of the variable is named {#platform/FR-331/S1}
- **GIVEN** a fixture product whose `config/config.exs` line 3 reads `System.get_env("LAGRANGE_PATH")`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names `config/config.exs`, line 3, and `Mix.Project.deps_paths()`

#### Scenario: a stylesheet source into the checkout is named {#platform/FR-331/S2}
- **GIVEN** a fixture app whose `assets/css/app.css` holds `@source "../../../../deps/lagrange/packages/lagrange_admin_kit/lib";`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names that file and line and the `lagrange_sources.css` import, and `mix compile` still exits 0

#### Scenario: the dependency-path form is not named {#platform/FR-331/S3}
- **GIVEN** a fixture product whose config reaches the kit only through `Mix.Project.deps_paths()` and whose stylesheets import `lagrange_sources.css`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names nothing in `config/` or `assets/`

### Requirement: `platform/FR-329` - a rollback and a status listing cover every layer

`mix lagrange.rollback` and `mix lagrange.migrations` SHALL run
`ecto.rollback` and `ecto.migrations` on the product's repo. Each run
SHALL pass one `--migrations-path` for each directory that
`Lagrange.Platform.Migrations.paths/1` returns for that repo, in that
order, followed by the caller's arguments. A `--migrations-path` given by
the caller SHALL replace the list, as it does for `mix lagrange.migrate`.

#### Scenario: a rollback reaches a framework migration {#platform/FR-329/S1}
- **GIVEN** a fixture product migrated over the kernel's layers and its own, whose newest migration is the kernel's
- **WHEN** `mix lagrange.rollback --step 1` runs
- **THEN** the kernel's newest migration is reverted and `schema_migrations` no longer lists its version

#### Scenario: the listing names every layer's migrations {#platform/FR-329/S2}
- **GIVEN** the fixture product of S1
- **WHEN** `mix lagrange.migrations` runs
- **THEN** its output lists each version from every directory `Lagrange.Platform.Migrations.paths/1` returns

#### Scenario: a given path replaces the list {#platform/FR-329/S3}
- **WHEN** `mix lagrange.migrations --migrations-path priv/repo/migrations` runs on the fixture product
- **THEN** its output lists only the product's own versions

### Requirement: `platform/FR-330` - codegen runs per layer

`mix lagrange.codegen [ARGS]` SHALL run `ash.codegen` once for each layer
of `platform/FR-047` that has its own `priv/repo/migrations`. Each run
SHALL take that layer's `ash_domains`, `priv/resource_snapshots` and
`priv/repo/migrations`. The product layer SHALL also take the domains of
each running extension whose `migrations_path/0` is `nil`. A layer under
the product's `deps/` directory SHALL run with `--check`, and its drift
SHALL be reported with the package's name, never written. A layer under
`LAGRANGE_PATH` SHALL be written.

#### Scenario: an extension with no migrations lands in the product layer {#platform/FR-330/S1}
- **GIVEN** a fixture product that registers an extension with one Ash domain, no migrations directory and a new resource
- **WHEN** `mix lagrange.codegen add_thing` runs
- **THEN** the resource's table is created by a migration in the product's `priv/repo/migrations`, and its snapshot is in the product's `priv/resource_snapshots`

#### Scenario: a fetched layer is checked, not written {#platform/FR-330/S2}
- **GIVEN** the fixture product with `LAGRANGE_PATH` unset and a kernel resource changed under `deps/lagrange`
- **WHEN** `mix lagrange.codegen` runs
- **THEN** nothing under `deps/` changes, and the output names `lagrange_kernel` as the layer with pending migrations

#### Scenario: a checkout under the variable is written {#platform/FR-330/S3}
- **GIVEN** the change of S2 made in a fixture clone that `LAGRANGE_PATH` names
- **WHEN** `mix lagrange.codegen grow_kernel` runs
- **THEN** the clone's `packages/lagrange_kernel/priv/repo/migrations` gains the migration
