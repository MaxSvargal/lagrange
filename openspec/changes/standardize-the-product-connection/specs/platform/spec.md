## REMOVED Requirements

### Requirement: `platform/FR-069` — one product name wherever a person sees one

**Reason**: `product_name:` goes, so the scenario of its override has no subject and a MODIFIED block may not drop it.
**Migration**: re-added under the same id below, with the declared identity name as the only name.

## MODIFIED Requirements

### Requirement: `platform/FR-079` — a product knows the framework checkout only to resolve its dependencies

A product SHALL name the framework checkout only where its `mix.exs` files
resolve path dependencies. Those files SHALL resolve it in one private
function, `LAGRANGE_PATH` else the default checkout. A product SHALL NOT
evaluate a `lagrange.exs` file, import a package's `config/*.exs` file, or
name a package's migrations directory. Code outside `mix.exs` and config
that needs the checkout, in a project that reaches `lagrange_kernel`, SHALL
call `Lagrange.Product.framework_root/0`. A test helper SHALL take the
framework's migrations from `LagrangeTestKit.migration_paths/0`.
`lagrange_kernel.upgrade` SHALL move a product from the old layout to this one,
rewriting each evaluation of `lagrange.exs` in any source file. It SHALL keep
`lagrange.exs` while a source still names it, and report each such place, and it
SHALL list each line of prose (a Markdown, YAML or text file, or a source comment)
that names `lagrange.exs`, by file and line, without blocking or rewriting it. It
SHALL remove each framework key whose value equals the package's default, and SHALL
NOT write a package's default into a product. A package's own suite wiring (its test
repo's connection, its fixtures) SHALL stay in the package.

#### Scenario: a fresh starter knows no checkout {#platform/FR-079/S1}
- **WHEN** the starter is generated with `--packages`
- **THEN** `Lagrange.Product.Wiring.findings/1` reports nothing, and its `mix.exs` resolves the packages through `lagrange/1`

#### Scenario: the upgrade moves a product off the old layout {#platform/FR-079/S2}
- **WHEN** `lagrange_kernel.upgrade` runs on a product shaped like Reelsberry: it has `lagrange.exs`, imports package config files per environment and lists package migration directories
- **THEN** `lagrange.exs` is gone, no file evaluates it, each environment keeps only the values that differ from a package's default, `config/config.exs` names no `AXONN_` variable and no package test repo or fixture, the test helper calls `LagrangeTestKit.start_platform/1` with the definition, and the findings are empty

#### Scenario: a reintroduced config import is caught {#platform/FR-079/S3}
- **WHEN** a product's config imports a package's `config/*.exs` again
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file and line

#### Scenario: a source the upgrade cannot rewrite keeps the file {#platform/FR-079/S4}
- **WHEN** `lagrange_kernel.upgrade` runs on a product with a source that builds the path to `lagrange.exs` and reads it
- **THEN** `lagrange.exs` stays, and `Lagrange.Product.Wiring.findings/1` names that source's file and line

#### Scenario: a domain reached only in test keeps its row {#platform/FR-079/S5}
- **WHEN** a product has an app that depends on `lagrange_model_access`, which reaches `lagrange_observability` only in test
- **THEN** the domains the platform derives for the test environment hold a row for `Lagrange.Observability`, production's hold none, and the product's config writes neither

#### Scenario: prose naming the file is listed and left alone {#platform/FR-079/S6}
- **WHEN** `lagrange_kernel.upgrade` runs on a product whose README, `openspec/config.yaml` and a source comment name `lagrange.exs`
- **THEN** `Lagrange.Product.Wiring.prose_findings/1` names each file and line, `findings/1` is empty, and the README is unchanged

#### Scenario: an upgrade leaves no copied default {#platform/FR-079/S7}
- **WHEN** a product that sets a key to the package's default is upgraded
- **THEN** the key is gone from its config, and a key with another value stays

### Requirement: `platform/FR-074` — an extension installs in one idempotent command

Each extension package SHALL ship an Igniter task `<package>.install` that
adds the extension to the product's `extensions` section and writes no key whose value
equals a default. It SHALL list each required key the product has not set. Running it a
second time SHALL change no file. It SHALL never overwrite a value the product already
sets.

#### Scenario: an extension is installed {#platform/FR-074/S1}
- **WHEN** `mix igniter.install lagrange_storage` runs in a product without storage
- **THEN** the product's `extensions` lists storage, no copied default is in its config, and the doctor passes

#### Scenario: a second install changes nothing {#platform/FR-074/S2}
- **WHEN** the same installer runs again
- **THEN** no file changes

#### Scenario: a required key is left to the product {#platform/FR-074/S3}
- **WHEN** an extension declares a required key with no default and the installer runs
- **THEN** no value is written and the installer's report names the key

## ADDED Requirements

### Requirement: `platform/FR-069` — one product name wherever a person sees one

Every product name the platform shows a person or a client (page titles,
the passkey relying-party name, the TOTP issuer, the mail sender name, the
MCP `serverInfo.name` and the admin root's `data-app`) SHALL be the declared
identity name. No config key SHALL hold a second name.

#### Scenario: the declared name shows {#platform/FR-069/S1}
- **WHEN** a product declares identity name "Reelsberry"
- **THEN** the sign-in page title, the passkey prompt, the TOTP issuer and the MCP `serverInfo.name` all read "Reelsberry"

#### Scenario: another declared name shows everywhere {#platform/FR-069/S2}
- **WHEN** a product declares identity name "Axonn"
- **THEN** every surface listed reads "Axonn"

### Requirement: `platform/FR-084` — one table names what a product connects with

The platform SHALL derive a product's database roles, its database names and the
variable of each platform setting from one table keyed by the product's app name.
An extension SHALL contribute the rows of its own settings, and those rows SHALL exist
only in a product that registers that extension.
The starter, the test kit, hosting and the doctor SHALL read their names from that
table. A product that departs from a derived name SHALL declare the departure on
its product definition.

#### Scenario: names derive from the app {#platform/FR-084/S1}
- **WHEN** the table is asked about the app `reelsberry`
- **THEN** it answers the role `reelsberry_app` and the test database `reelsberry_test`, and no row of an extension it does not register

#### Scenario: a declared departure {#platform/FR-084/S2}
- **WHEN** a product declares the role `shop_owner`
- **THEN** the starter, the test kit, hosting and the doctor all answer `shop_owner`

### Requirement: `platform/FR-085` — a package answers its own defaults

A package SHALL answer each key that has a default from its own code. A package
SHALL take its Ash domains from the extensions the product declares. A starter
generated by `lagrange_kernel` SHALL set no key whose value equals a package's
default.

#### Scenario: a product that sets nothing {#platform/FR-085/S1}
- **WHEN** a product sets no engine or kernel key beyond its product and repo
- **THEN** the release boots and a pipeline settles

#### Scenario: an extension brings its domains {#platform/FR-085/S2}
- **WHEN** a product declares the storage extension and no `ash_domains` row for it
- **THEN** the storage domains are registered

### Requirement: `platform/FR-086` — a product starts the platform with one child

A product SHALL start the platform by supervising one child that names its product
definition. That child SHALL run the boot checks and then start everything the platform
runs in the product's tree, in order. A product's own children SHALL be able to start
before or after that child. The child SHALL accept an option for each part a product may
replace or leave out. The platform SHALL answer a product's job configuration without
starting anything.

#### Scenario: the one child {#platform/FR-086/S1}
- **WHEN** a product's supervisor holds the one child and its own endpoint
- **THEN** the repo, the job queue, the platform supervisor, the extensions and the engine are running, and a table a child owns ahead of the platform outlives the job queue

#### Scenario: the old entries are gone {#platform/FR-086/S2}
- **WHEN** a product's `Application` calls the former boot or children functions
- **THEN** `compile --warnings-as-errors` fails and the upgrader's report names the replacement

#### Scenario: a child naming another product {#platform/FR-086/S3}
- **WHEN** the child names a product other than the one `config :lagrange_kernel` holds
- **THEN** the start fails with an error naming both

### Requirement: `platform/FR-087` — a product reads the platform's runtime settings with one call

The platform SHALL give `runtime.exs` one call that reads every platform setting
from the variables the name table lists. That call SHALL work in a release. A
required variable that is absent in production SHALL fail the boot by naming that
variable.

#### Scenario: a release reads its settings {#platform/FR-087/S1}
- **WHEN** a release boots with the table's variables set
- **THEN** the platform's settings hold their values

#### Scenario: a variable is missing {#platform/FR-087/S2}
- **WHEN** a production boot lacks a required variable
- **THEN** the boot fails with an error naming the variable

### Requirement: `platform/FR-089` — the size of a product's connection only falls

A product's gate SHALL count the framework keys in its config files against a ceiling
file the product holds. A framework key is a `config` call on an app that holds an API
snapshot, or a key under a product's app whose name is a framework module. The gate
SHALL fail when the count exceeds the ceiling. When the count falls below the ceiling,
the gate SHALL pass and print the lower ceiling to commit, as `testing/FR-293` does.

#### Scenario: a new key {#platform/FR-089/S1}
- **WHEN** a product adds a framework key past its ceiling
- **THEN** the gate fails and names the key

#### Scenario: a count falls {#platform/FR-089/S2}
- **WHEN** a product's count falls below its ceiling
- **THEN** the gate passes and prints the lower ceiling

### Requirement: `platform/FR-090` — an upgrade that left work behind does not pass

`mix lagrange.upgrade` SHALL exit non-zero when an upgrader kept a file it was meant to
remove or could not rewrite a place it was meant to rewrite. It SHALL list each such
place by file and line.

#### Scenario: the upgrader cannot finish {#platform/FR-090/S1}
- **WHEN** an upgrader keeps `lagrange.exs` because a source still names it
- **THEN** the task exits non-zero and names that source

### Requirement: `platform/FR-091` — a graph's contexts may live in the Gatehouse config

The graph configuration SHALL accept contexts as a list or as a path to a file. The
starter SHALL write them as a list.

#### Scenario: inline contexts {#platform/FR-091/S1}
- **WHEN** `.gatehouse.exs` holds the contexts as a list
- **THEN** the graph and the brief read the same contexts a file would give

#### Scenario: a file stays valid {#platform/FR-091/S2}
- **WHEN** `.gatehouse.exs` names a contexts file
- **THEN** the graph and the brief read that file

### Requirement: `platform/FR-102` — a product's definition holds its wiring facts

A product SHALL declare its pipelines, event sinks, participants and payment provider on
its product definition. A package SHALL read them through the definition. The definition
SHALL NOT hold one fact under two names.

#### Scenario: a pipeline declared on the definition {#platform/FR-102/S1}
- **WHEN** a product declares a pipelines module on its definition and sets no key for it
- **THEN** the engine runs that module's pipelines

#### Scenario: an upgrade moves the keys {#platform/FR-102/S2}
- **WHEN** a product that sets `pipelines:` and `product_name` as config is upgraded
- **THEN** the definition holds them, and the keys are gone
