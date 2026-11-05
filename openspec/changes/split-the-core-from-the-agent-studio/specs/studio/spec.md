## ADDED Requirements

### Requirement: `studio/FR-001` - the agent studio is one package a product adds

The chat shell, the agent admin pages and the live agent feed SHALL ship
together in `lagrange_studio` under `LagrangeStudio.*`. A product that
lists the package SHALL get the studio's routes, its admin pages through
the admin kit's page declaration, and the feed as a child it starts. A
product that does not list it SHALL compile and boot with no studio
module, route, page or child, and SHALL need no configuration to say so.

#### Scenario: a product with the studio {#studio/FR-001/S1}
- **GIVEN** a fixture product that lists `lagrange_studio` and mounts the admin kit
- **WHEN** it boots and an operator opens `/agents/live`
- **THEN** the page answers 200 and the feed `LagrangeStudio.AtlasLive.Feed` is running under the product's supervisor

#### Scenario: a product without the studio {#studio/FR-001/S2}
- **GIVEN** the fixture product of S1 without `lagrange_studio` in its `mix.exs`
- **WHEN** it boots and an operator opens the admin home
- **THEN** the build holds no `LagrangeStudio` module, no agent page is listed, and no feed process is running
