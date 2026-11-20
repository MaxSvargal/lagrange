## ADDED Requirements

### Requirement: `deployment/FR-450` - one command puts a product on a loop host

`mix host.add_product <repo>` SHALL add the product to the host's inventory from its mirror, converge the host, run the clone's `mix lagrange.loop setup` as the loop account, and print the probe rows for that product. Run twice, it SHALL change nothing the second time.

#### Scenario: a product joins a host that has none of it {#deployment/FR-450/S1}
- **GIVEN** a converged loop host whose inventory has no row for Reelsberry, and a Reelsberry mirror on it
- **WHEN** the operator runs `mix host.add_product reelsberry`
- **THEN** the host has a Reelsberry clone with a ready loop database and its probe rows report ok

### Requirement: `deployment/FR-451` - a probe failure names its fix

Every `fail` row `mix host.probe` prints SHALL name the command or converge variable that fixes it. `mix host.probe --fix` SHALL run the fixes that are a converge and print the others.

#### Scenario: a missing archive names the converge that installs it {#deployment/FR-451/S1}
- **GIVEN** a loop account without the `phx_new` archive
- **WHEN** the operator runs `mix host.probe --loop`
- **THEN** the `loop:phx_new` row is `fail` and names the converge variable that installs the archive

### Requirement: `deployment/FR-452` - setup leaves a warm worktree slot

`mix lagrange.loop setup` SHALL prepare one worktree slot for the product with its deps fetched and compiled, and the next run SHALL take that slot before it prepares a new one.

#### Scenario: the first run starts on its first task {#deployment/FR-452/S1}
- **GIVEN** a product whose `mix lagrange.loop setup` has finished
- **WHEN** the first `mix lagrange.loop run <change>` starts
- **THEN** the run does not fetch deps or compile from a cold tree before its first task
