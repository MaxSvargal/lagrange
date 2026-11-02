## MODIFIED Requirements

### Requirement: `testing/FR-920` — a product's suite starts the platform with one call

The test kit SHALL give a product's test helper one call that gives the suite its
database first and then starts the product's application with the platform's fakes.
A product's `test` command SHALL leave the application unstarted until that call. A
product's config SHALL NOT need a key to make the platform's suite wiring work. A
suite SHALL be able to replace any fake through an option to that call. That call SHALL
accept the suite's own tiers and after-start step.

#### Scenario: a helper with one call {#testing/FR-920/S1}
- **WHEN** a product's test helper holds only that call and its own repo
- **THEN** a test running a pipeline passes with no framework key in `config/test.exs`

#### Scenario: a replaced fake {#testing/FR-920/S2}
- **WHEN** a suite passes its own engine glue to the call
- **THEN** the engine's tests in that suite use that glue

#### Scenario: a product whose test command starts the application {#testing/FR-920/S3}
- **WHEN** a product's `mix.exs` has no `test` alias passing `--no-start`, in its text or through a local function it names that hands the flag to `Mix.Task.run` or `Mix.Task.rerun`
- **THEN** `Lagrange.Product.Wiring.findings/1` names that file

#### Scenario: a host product's suite runs no standalone migration {#testing/FR-920/S4}
- **WHEN** a product's config names a project resource other than the standalone one and its suite takes `LagrangeTestKit.migration_paths/0`
- **THEN** those paths leave out the standalone migration, and a product on the standalone project keeps it
