## ADDED Requirements

### Requirement: `deployment/FR-587` - any fleet row may carry a harness, and the fleet records what a host may never hold

A fleet row of any role SHALL accept `harness:` (the accounts signed in on that host, each with `user` or `dir`, and the products whose runs that harness may take) and `never:` (products the host may not hold). `LagrangeHost.Fleet.derive/2` SHALL refuse a row that lists a product in `never:` and in `products` or `harness: [products:]`. `mix host.fleet hosts --json` SHALL print per host its name, role, products, `never:`, harness accounts and the capabilities its last `mix host.probe` recorded (toolchain pins, `playwright`, `qpdf`, Postgres connections left, cores, memory, free disk) with the probe's time.

#### Scenario: a never product is refused {#deployment/FR-587/S1}
- **GIVEN** a fleet row `dev1` with products lagrange and axonn and `never: ["axonn"]`
- **WHEN** the fleet is derived
- **THEN** it returns an error naming row `dev1` and product `axonn`

#### Scenario: a check host may carry a harness and the list shows it {#deployment/FR-587/S2}
- **GIVEN** a fleet of a `:loop` row and a `:check` row `check-178` with `harness:` holding account `a` as user `agent` for product lagrange, and a recorded probe of `check-178` with `qpdf` present and 30 Postgres connections left
- **WHEN** the fleet is derived and `mix host.fleet hosts --json` runs
- **THEN** the derive succeeds, and the `check-178` entry holds role `check`, harness account `a`, `qpdf: true`, `pg_connections_left: 30` and the probe's time, and the `:loop` entry holds `probed_at: null`

### Requirement: `deployment/FR-588` - one canonical mirror per product and the others fetch caches

For each product, the loop mirror of `deployment/FR-557` SHALL be its canonical mirror. On every other host that holds the product, the `loop_host` play SHALL configure each clone it makes for runs or lanes to fetch from the host's own mirror and to push to the canonical mirror's URL (`remote.origin.pushurl`).

#### Scenario: a clone on a cache host pushes to the canonical mirror {#deployment/FR-588/S1}
- **GIVEN** a fleet where `dev1` holds the loop of lagrange and `check-178` holds lagrange's mirror
- **WHEN** the play's clone task runs for lagrange on `check-178` in a local play
- **THEN** the clone's `remote.origin.url` is the local mirror path and `remote.origin.pushurl` is the canonical URL on `dev1`
