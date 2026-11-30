## ADDED Requirements

### Requirement: `verification/FR-1420` - a generated app that stores data vendors the verification package

`mix lagrange_gen.gen.backend` SHALL write `lagrange_resource`'s `lib` and
`test_kit` under `vendor/lagrange_resource` and name it in `mix.exs` by
path in the app's own environment. An app without a database SHALL hold
neither. `mix lagrange_gen.upgrade` SHALL write both once into an app with
a database that lacks them, and SHALL NOT change a file a person edited.

#### Scenario: a backend brings the package {#verification/FR-1420/S1}
- **GIVEN** an application written by `mix lagrange_gen.new`
- **WHEN** `mix lagrange_gen.gen.backend` runs
- **THEN** `mix.exs` names `vendor/lagrange_resource`, and the package's `lib` and `test_kit` are under it

#### Scenario: an app with no database {#verification/FR-1420/S2}
- **WHEN** `mix lagrange_gen.new` writes an application
- **THEN** it has no `vendor/lagrange_resource` and no such dependency

#### Scenario: an app generated before {#verification/FR-1420/S3}
- **GIVEN** an app with a database, no `lagrange_resource` and a `test/support/examples_product.ex` a person wrote
- **WHEN** `mix lagrange_gen.upgrade` runs
- **THEN** the package is vendored and named, and the person's file is byte for byte as it was

### Requirement: `verification/FR-1421` - a generated app that stores data names its product module

`mix lagrange_gen.gen.backend` SHALL write a product module
(`verification/FR-1233`) under `test/support` and name it as
`examples_product:` in the test configuration. Without organizations its
member and only actor kind SHALL be the visitor; with them, its tenants
SHALL be the app's organizations and its actor kinds their roles.

#### Scenario: a plain app's visitor {#verification/FR-1421/S1}
- **GIVEN** an app with a backend and no organizations
- **WHEN** `mix lagrange_gen.gen.entity Note body:string` runs
- **THEN** the entity has its `verification` section and companions, and its companions run as the visitor

#### Scenario: an app with organizations {#verification/FR-1421/S2}
- **WHEN** `mix lagrange_gen.gen.organizations` runs
- **THEN** the product module answers a fresh organization as `tenant/1` and the app's roles as `actor_kinds/0`
