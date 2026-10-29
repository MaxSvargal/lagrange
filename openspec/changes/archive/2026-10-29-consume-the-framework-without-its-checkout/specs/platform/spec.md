## ADDED Requirements

### Requirement: `platform/FR-079` — a product knows the framework checkout only to resolve its dependencies

A product SHALL name the framework checkout only where its `mix.exs` files
resolve path dependencies. Those files SHALL resolve it in one private
function, `LAGRANGE_PATH` else the default checkout. A product SHALL NOT
evaluate a `lagrange.exs` file, import a package's `config/*.exs` file, or
name a package's migrations directory. Package defaults SHALL live in the
package. A test helper SHALL take the framework's migrations from
`LagrangeTestKit.migration_paths/0`. `lagrange_kernel.upgrade` SHALL move a
product from the old layout to this one. The product's resulting
configuration in each environment SHALL equal what its package imports
produced, except that paths in the inlined files now resolve against the
product's config directory.

#### Scenario: a fresh starter knows no checkout {#platform/FR-079/S1}
- **WHEN** the starter is generated with `--packages`
- **THEN** `Lagrange.Product.Wiring.findings/1` reports nothing, and its `mix.exs` resolves the packages through `lagrange/1`

#### Scenario: the upgrade moves a product off the old layout {#platform/FR-079/S2}
- **WHEN** `lagrange_kernel.upgrade` runs on a product shaped like Reelsberry: it has `lagrange.exs`, imports package config files per environment and lists package migration directories
- **THEN** `lagrange.exs` is gone, no file evaluates it, the package config is inlined per environment with the same values, the test helper calls `LagrangeTestKit.migration_paths/0`, and the findings are empty

#### Scenario: a reintroduced config import is caught {#platform/FR-079/S3}
- **WHEN** a product's config imports a package's `config/*.exs` again
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file and line
