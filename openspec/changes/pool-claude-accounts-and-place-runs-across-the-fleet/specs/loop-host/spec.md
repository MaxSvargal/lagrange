## ADDED Requirements

### Requirement: `deployment/FR-587` - the fleet is a host registry with capabilities and placement rules

A fleet row SHALL accept `never:`, a list of products the host may not hold. `LagrangeHost.Fleet.derive/2` SHALL refuse a row that lists a product in both `products` and `never:`. `mix host.fleet hosts --json` SHALL print per host its name, role, products, `never:`, `agents:` and the capabilities its last `mix host.probe` recorded (toolchain pins, `playwright`, `qpdf`, Postgres connections left, cores, memory, free disk) with the probe's time.

#### Scenario: a never product is refused {#deployment/FR-587/S1}
- **GIVEN** a fleet row `dev1` with products lagrange and axonn and `never: ["axonn"]`
- **WHEN** the fleet is derived
- **THEN** it returns an error naming row `dev1` and product `axonn`

#### Scenario: the registry carries the probe's facts {#deployment/FR-587/S2}
- **GIVEN** a fleet of two rows and a recorded probe of the second with `qpdf` present and 30 Postgres connections left
- **WHEN** `mix host.fleet hosts --json` runs
- **THEN** the second host's entry holds `qpdf: true`, `pg_connections_left: 30` and the probe's time, and the first host's entry holds `probed_at: null`

### Requirement: `deployment/FR-588` - one canonical mirror per product and the others fetch caches

For each product, the loop mirror of `deployment/FR-557` SHALL be its canonical mirror. On every other host that holds the product, the `loop_host` play SHALL configure each clone it makes for runs to fetch from the host's own mirror and to push to the canonical mirror's URL (`remote.origin.pushurl`).

#### Scenario: a clone on a cache host pushes to the canonical mirror {#deployment/FR-588/S1}
- **GIVEN** a fleet where `dev1` holds the loop of lagrange and `check-178` holds lagrange's mirror
- **WHEN** the play's clone task runs for lagrange on `check-178` in a local play
- **THEN** the clone's `remote.origin.url` is the local mirror path and `remote.origin.pushurl` is the canonical URL on `dev1`
