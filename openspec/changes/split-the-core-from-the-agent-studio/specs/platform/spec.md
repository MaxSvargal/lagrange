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

### Requirement: `platform/FR-143` - the agent studio sits above the core

The chat shell and the agent admin pages SHALL live in a package that no
core package depends on. A core package file that names a studio module
SHALL fail the layers check, naming the file and the module.

#### Scenario: a core file names the studio {#platform/FR-143/S1}
- **GIVEN** a web kit file that names a `LagrangeStudio` module
- **WHEN** the layers check runs
- **THEN** it fails, naming that file and that module

#### Scenario: the studio names the core {#platform/FR-143/S2}
- **GIVEN** a studio file that names `LagrangeWeb.Shell.Router`
- **WHEN** the layers check runs
- **THEN** it reports nothing for that reference
