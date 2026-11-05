## ADDED Requirements

### Requirement: `admin-console/FR-063` - the agent pages are one optional package a product adds

The agent admin pages and the live agent feed SHALL ship together in
`lagrange_engine_admin`, outside the admin kit. A product that lists the
package SHALL get the agent pages through the admin kit's page
declaration and the feed as a child of its extension. A product that
does not list it SHALL compile and boot with the admin kit and no agent
page, no feed and no engine module, and SHALL need no configuration to
say so.

#### Scenario: a product with the agent pages {#admin-console/FR-063/S1}
- **GIVEN** a fixture product that lists `lagrange_engine_admin` and mounts the admin kit
- **WHEN** it boots and an operator opens `/agents/live`
- **THEN** the page answers 200 and `LagrangeEngineAdmin.AtlasLive.Feed` is running under `Lagrange.Platform`

#### Scenario: a product without them {#admin-console/FR-063/S2}
- **GIVEN** the fixture product of S1 without `lagrange_engine_admin` in its `mix.exs`
- **WHEN** it boots and an operator opens the admin home
- **THEN** the build holds no `LagrangeEngineAdmin` or `Lagrange.Engine` module, no agent page is listed, and no feed process is running
