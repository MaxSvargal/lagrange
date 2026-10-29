## MODIFIED Requirements

### Requirement: `platform/FR-079` — a product knows the framework checkout only to resolve its dependencies

A product SHALL name the framework checkout only where its `mix.exs` files
resolve path dependencies. Those files SHALL resolve it in one private
function, `LAGRANGE_PATH` else the default checkout. A product SHALL NOT
evaluate a `lagrange.exs` file, import a package's `config/*.exs` file, or
name a package's migrations directory. Code outside `mix.exs` and config
that needs the checkout, in a project that reaches `lagrange_kernel`, SHALL
call `Lagrange.Product.framework_root/0`. Package defaults SHALL live in the
package. A test helper SHALL take the framework's migrations from
`LagrangeTestKit.migration_paths/0`. `lagrange_kernel.upgrade` SHALL move a
product from the old layout to this one, rewriting each evaluation of
`lagrange.exs` in any source file. It SHALL keep `lagrange.exs` while a
source still names it, and report each such place. Of the keys the package imports
gave the product, it SHALL write only the product-owned keys the product
does not set itself, with the values the imports gave, into the product's
config file, or into an environment's file when only some environments had
them. A package's own suite wiring (its test repo's connection, its
fixtures, its `AXONN_*` reads) SHALL stay in the package.

#### Scenario: a fresh starter knows no checkout {#platform/FR-079/S1}
- **WHEN** the starter is generated with `--packages`
- **THEN** `Lagrange.Product.Wiring.findings/1` reports nothing, and its `mix.exs` resolves the packages through `lagrange/1`

#### Scenario: the upgrade moves a product off the old layout {#platform/FR-079/S2}
- **WHEN** `lagrange_kernel.upgrade` runs on a product shaped like Reelsberry: it has `lagrange.exs`, imports package config files per environment and lists package migration directories
- **THEN** `lagrange.exs` is gone, no file evaluates it, each environment keeps the product-owned values the imports gave, `config/config.exs` names no `AXONN_` variable and no package test repo or fixture, the test helper calls `LagrangeTestKit.migration_paths/0`, and the findings are empty

#### Scenario: a reintroduced config import is caught {#platform/FR-079/S3}
- **WHEN** a product's config imports a package's `config/*.exs` again
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file and line

#### Scenario: a source the upgrade cannot rewrite keeps the file {#platform/FR-079/S4}
- **WHEN** `lagrange_kernel.upgrade` runs on a product with a source that builds the path to `lagrange.exs` and reads it
- **THEN** `lagrange.exs` stays, and `Lagrange.Product.Wiring.findings/1` names that source's file and line
