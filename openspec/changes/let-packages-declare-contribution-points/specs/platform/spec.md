## ADDED Requirements

Reason (`platform/FR-072`): the extension contract has a fixed callback list, and a package that lets another add to it today reads a list from application env.

### Requirement: `platform/FR-258` — a contribution point returns the contributions of every loaded application

A module that declares a contribution point SHALL be able to ask `Lagrange.Contribution.for(point)` for the modules that declared a contribution to it in any loaded application, ordered by `order:` and then by module name. Reading the result SHALL need no application env and no product configuration.

#### Scenario: two packages contribute {#platform/FR-258/S1}
- **GIVEN** a point `:channel` in one application and a contribution to it in each of two others, with `order: 2` and `order: 1`
- **WHEN** `Lagrange.Contribution.for(:channel)` runs
- **THEN** it returns the order-1 module and then the order-2 module

#### Scenario: an application that is not loaded {#platform/FR-258/S2}
- **GIVEN** the same contributions and one of the two applications not loaded
- **WHEN** `Lagrange.Contribution.for(:channel)` runs
- **THEN** it returns only the loaded application's module

### Requirement: `platform/FR-259` — a contribution meets its point's behaviour and names a point that exists

A contribution that does not export the callbacks of its point's behaviour SHALL fail to compile naming the missing callbacks. A contribution whose point no loaded application declares SHALL stop the boot naming the module and the point.

#### Scenario: a missing callback {#platform/FR-259/S1}
- **GIVEN** a point whose behaviour requires `send/2` and a contribution that defines no `send/2`
- **WHEN** the contribution compiles
- **THEN** the build fails naming `send/2`

#### Scenario: an unknown point {#platform/FR-259/S2}
- **GIVEN** a contribution to `:ghost` and no application that declares `:ghost`
- **WHEN** the boot checks run
- **THEN** the boot stops naming the module and `:ghost`

### Requirement: `platform/FR-260` — the inventory lists and checks every point

`mix lagrange.contributions` SHALL print each point with its behaviour and its contributions in order. With `--check` it SHALL exit non-zero on a contribution to an unknown point, on two points with one name, and on a contribution that misses its behaviour.

#### Scenario: the listing {#platform/FR-260/S1}
- **GIVEN** one point with two contributions
- **WHEN** `mix lagrange.contributions` runs
- **THEN** it prints the point, its behaviour and the two modules in order

#### Scenario: two points with one name {#platform/FR-260/S2}
- **GIVEN** two applications that each declare a point named `:channel`
- **WHEN** `mix lagrange.contributions --check` runs
- **THEN** it exits non-zero naming both modules
