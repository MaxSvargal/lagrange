## ADDED Requirements

### Requirement: `platform/FR-318` - an app takes a Lagrange package with one call

A product `mix.exs` SHALL take each Lagrange package as `{:name,
lagrange(:name)}`, optionally followed by options of its own, where the
private function `lagrange/1` SHALL return `path:` the package directory
under `LAGRANGE_PATH`, else under the umbrella root's `deps/lagrange`, and
`env: Mix.env()`. `lagrange_kernel.upgrade` SHALL rewrite each `path:` into
the checkout, with or without `env: Mix.env()`, into that form, keep every
other option of the line, define `lagrange/1` once per file, and remove an
attribute that held the checkout path once nothing reads it. A line it
cannot rewrite SHALL stay as it is and SHALL be reported by file and line.
`Lagrange.Product.Wiring.findings/1` SHALL name a `path:` into the checkout
outside `lagrange/1` and an `env:` written beside a `lagrange/1` call. No
finding SHALL fail a build.

#### Scenario: the upgrade rewrites an attribute form {#platform/FR-318/S1}
- **GIVEN** a fixture app `mix.exs` with `@lagrange System.get_env("LAGRANGE_PATH") || Path.expand("../../deps/lagrange", __DIR__)` and `{:lagrange_engine, path: "#{@lagrange}/packages/lagrange_engine", env: Mix.env(), only: :test}`
- **WHEN** `mix lagrange_kernel.upgrade` runs
- **THEN** the line reads `{:lagrange_engine, lagrange(:lagrange_engine) ++ [only: :test]}`, the attribute is gone, `lagrange/1` is defined once, and a second run changes nothing

#### Scenario: the call follows the variable {#platform/FR-318/S2}
- **GIVEN** the rewritten app of S1 and `LAGRANGE_PATH` naming a fixture framework clone
- **WHEN** `mix deps.loadpaths` runs
- **THEN** `lagrange_engine` loads from that clone, and with the variable unset it loads from `deps/lagrange/packages/lagrange_engine`

#### Scenario: a hand form is named {#platform/FR-318/S3}
- **GIVEN** an app `mix.exs` holding one `path:` into the checkout and one `lagrange(:lagrange_kernel) ++ [env: :test]`
- **WHEN** `Lagrange.Product.Wiring.findings/1` runs
- **THEN** it names both lines with the form to write, and `mix compile` still exits 0

#### Scenario: an unparsed line is kept {#platform/FR-318/S4}
- **GIVEN** an app `mix.exs` whose Lagrange line builds its path through a local variable
- **WHEN** `mix lagrange_kernel.upgrade` runs
- **THEN** the line is unchanged and the report names its file and line

### Requirement: `platform/FR-319` - one dependency fetch gives a product what its tests compile

A Lagrange package SHALL NOT declare `optional: true` a dependency its own
compile needs in the env a product loads it in, and a package a product
takes `only: :test` SHALL NOT limit its own dependencies with `only:`. A
product whose apps take `lagrange_test_kit_web` `only: :test` SHALL compile
its tests after one `mix deps.get` run in `:dev`. A kernel test over every
`packages/*/mix.exs` SHALL fail on a package `mix.exs` that breaks either rule, naming the package,
the dependency and the line.

#### Scenario: a dev fetch is enough for the tests {#platform/FR-319/S1}
- **GIVEN** a fixture product whose web app takes `lagrange_test_kit_web` through `lagrange/1` with `only: :test`, and an empty `deps`
- **WHEN** `mix deps.get` runs with `MIX_ENV` unset, then `MIX_ENV=test mix compile`
- **THEN** both exit 0 and `deps/phoenix_test` and `deps/phoenix_test_playwright` exist

#### Scenario: a hidden need is refused {#platform/FR-319/S2}
- **GIVEN** a fixture package declaring `{:igniter, "~> 0.6", optional: true}` and a module that calls `Igniter` outside `Code.ensure_loaded?/1`
- **WHEN** the package dependency test runs
- **THEN** it fails naming the package, `igniter` and the line

#### Scenario: gatehouse compiles without a product line {#platform/FR-319/S3}
- **GIVEN** a fixture product taking `gatehouse` through `lagrange/1` with no `igniter` line of its own
- **WHEN** `MIX_ENV=test mix compile` runs after `mix deps.get`
- **THEN** it exits 0

### Requirement: `platform/FR-320` - the test template compiles from the product's lock

`Lagrange.Platform.Release.Template.build/3`, run inside a product, SHALL
resolve every dependency it compiles from the product's `mix.lock`. When
the product's lock and the framework checkout's lock name different
versions of a dependency the template compiles, the build SHALL print one
line per dependency naming both versions and SHALL go on. It SHALL fail
only when the product's lock does not resolve, naming the dependency and
the `mix deps.get` to run.

#### Scenario: a patch drift builds {#platform/FR-320/S1}
- **GIVEN** a fixture product whose lock has `rewrite` 1.3.1 and `phoenix` 1.8.17, and a framework checkout whose lock has 1.3.0 and 1.8.16
- **WHEN** the template builds
- **THEN** it exits 0, compiles `rewrite` 1.3.1, and prints both versions of each

#### Scenario: an unresolved lock names the fetch {#platform/FR-320/S2}
- **GIVEN** the product of S1 with `deps/rewrite` missing
- **WHEN** the template builds
- **THEN** it fails naming `rewrite` and `mix deps.get`
