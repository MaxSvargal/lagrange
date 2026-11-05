## ADDED Requirements

### Requirement: `platform/FR-142` - a product on the web kit compiles no engine, billing or storage

The web kit SHALL depend at runtime on no flow engine, billing or storage
package. A product that lists the web kit and none of those packages SHALL
compile and SHALL serve sign-in, organization switching and its screens.
A web kit route whose controller needs an absent package SHALL NOT be
mounted.

#### Scenario: a web kit only product {#platform/FR-142/S1}
- **GIVEN** a fixture product whose `mix.exs` lists `lagrange_web_kit` and no engine, billing or storage package
- **WHEN** it compiles and its sign-in page is requested
- **THEN** the build holds no module under `Lagrange.Engine`, `Lagrange.Billing` or `Lagrange.Storage`, and the sign-in page answers 200

#### Scenario: billing listed again {#platform/FR-142/S2}
- **GIVEN** the fixture product of S1 with `lagrange_billing` added
- **WHEN** it compiles and the billing notification route is requested with a valid provider body
- **THEN** the route is mounted and answers as it does on `main`

### Requirement: `platform/FR-143` - the framework holds no part its move list sent to a product

A module or file the framework's moved list (`ops/moved.tsv`) sent to a
product's repository SHALL NOT be defined again in any package of the
framework. A framework package that defines one SHALL fail the check,
naming the file, the module and the product the list sent it to.

#### Scenario: a moved module comes back {#platform/FR-143/S1}
- **GIVEN** a web kit file that defines a module the move list sent to Axonn's repository
- **WHEN** the check runs
- **THEN** it fails, naming that file, that module and Axonn

#### Scenario: a module the list kept {#platform/FR-143/S2}
- **GIVEN** a web kit file that defines `LagrangeWeb.Shell.Router`, which the list kept
- **WHEN** the check runs
- **THEN** it reports nothing for that file
